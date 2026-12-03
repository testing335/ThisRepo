import { cron, env, json, optionalEnv, parseResponse, remote, serve, system } from '../_shared/http.ts';
import { requireValue } from '../_shared/domain.js';
function base64url(bytes){return btoa(String.fromCharCode(...bytes)).replace(/=/g,'').replace(/\+/g,'-').replace(/\//g,'_');}
function encoded(value){return base64url(new TextEncoder().encode(JSON.stringify(value)));}
async function accessToken(){
  const credentials=JSON.parse(env('FCM_SERVICE_ACCOUNT_JSON'));const now=Math.floor(Date.now()/1000);
  requireValue(credentials.type==='service_account'&&credentials.client_email&&credentials.private_key&&credentials.project_id,'INVALID_FCM_CONFIG','A Firebase service account is required.',503);
  const content=`${encoded({alg:'RS256',typ:'JWT'})}.${encoded({iss:credentials.client_email,scope:'https://www.googleapis.com/auth/firebase.messaging',aud:'https://oauth2.googleapis.com/token',iat:now,exp:now+3600})}`;
  const pem=credentials.private_key.replace(/-----[^-]+-----/g,'').replace(/\s/g,'');const key=await crypto.subtle.importKey('pkcs8',Uint8Array.from(atob(pem),x=>x.charCodeAt(0)),{name:'RSASSA-PKCS1-v1_5',hash:'SHA-256'},false,['sign']);
  const signature=await crypto.subtle.sign('RSASSA-PKCS1-v1_5',key,new TextEncoder().encode(content));
  const token=await parseResponse(await remote('https://oauth2.googleapis.com/token',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:new URLSearchParams({grant_type:'urn:ietf:params:oauth:grant-type:jwt-bearer',assertion:`${content}.${base64url(new Uint8Array(signature))}`})}));
  return {token:token.access_token,project:credentials.project_id};
}
serve(async (req, correlation)=>{
  cron(req);await system('housekeeping',{},correlation);let sent=0,skipped=0,failed=0,pushError='';
  // Isolate push outages so closure finalisation and evidence cleanup always run (#45).
  if(optionalEnv('FCM_SERVICE_ACCOUNT_JSON')){
    try{
      const credentials=await accessToken();const jobs=await system('lease_push',{},correlation);
      for(const job of jobs){
        if(!job.push_enabled||!job.tokens?.length){
          await system('finish_push',{id:job.id,status:'skipped',delivered:false,error_code:''},correlation);
          skipped++;continue;
        }
        const deliveredTokens=[];let allDelivered=true,errorCode='';
        for(const token of job.tokens){try{
          const response=await remote(`https://fcm.googleapis.com/v1/projects/${encodeURIComponent(credentials.project)}/messages:send`,{method:'POST',headers:{Authorization:`Bearer ${credentials.token}`,'Content-Type':'application/json'},body:JSON.stringify({message:{token,notification:{title:job.event.title,body:job.event.body},data:{event_id:job.event.id,entity_type:job.event.entity_type??'',entity_id:job.event.entity_id??''},android:{priority:'high',ttl:'3600s',collapse_key:job.event.id,notification:{tag:job.event.id,channel_id:'pnc_updates'}}}})});
          const payload=await response.json();
          if(response.ok){
            deliveredTokens.push(token);
            try{await system('record_push_token_delivered',{id:job.id,token},correlation);}catch(_){}
          }
          else{
            const code=payload.error?.details?.find(x=>x.errorCode)?.errorCode??String(response.status);
            if(code==='UNREGISTERED'){
              await system('invalid_token',{token},correlation);
              deliveredTokens.push(token);
              try{await system('record_push_token_delivered',{id:job.id,token},correlation);}catch(_){}
            }else{allDelivered=false;errorCode=code;}
          }
        }catch(_){allDelivered=false;errorCode='DELIVERY_INTERRUPTED';}}
        await system('finish_push',{id:job.id,status:allDelivered?'delivered':'retry',delivered:allDelivered,delivered_tokens:deliveredTokens,error_code:errorCode},correlation);
        if(allDelivered)sent++;else failed++;
      }
    }catch(_){pushError='FCM_UNAVAILABLE';}
  }
  const purge=await system('files_to_purge',{},correlation);const key=env('SUPABASE_SERVICE_ROLE_KEY');let purged=0,purgeFailed=0,purgeHeld=0,closed=0,closureFailed=0;
  for(const closure of await system('closures_to_finalize',{},correlation)){
    try{
      await parseResponse(await remote(`${env('SUPABASE_URL')}/auth/v1/admin/users/${closure.user_id}`,{method:'PUT',headers:{apikey:key,Authorization:`Bearer ${key}`,'Content-Type':'application/json'},body:JSON.stringify({ban_duration:'876000h'})}));
      await system('close_account',closure,correlation);
      closed++;
    }catch(_){closureFailed++;/* A later run retries revocation; no user data is logged. */}
  }
  // Re-verify each claimed file is still unheld right before storage delete (#42).
  for(const file of purge){
    try{
      const check=await system('file_purge_check',{id:file.id},correlation);
      if(!check?.eligible){purgeHeld++;continue;}
      await parseResponse(await remote(`${env('SUPABASE_URL')}/storage/v1/object/pnc-private`,{method:'DELETE',headers:{apikey:key,Authorization:`Bearer ${key}`,'Content-Type':'application/json'},body:JSON.stringify({prefixes:[file.path]})}));
      await system('file_purged',{id:file.id},correlation);purged++;
    }catch(_){
      purgeFailed++;
      try{await system('file_purge_failed',{id:file.id},correlation);}catch(__){}
    }
  }
  const result={housekeeping:true,push_configured:Boolean(optionalEnv('FCM_SERVICE_ACCOUNT_JSON')),push_error:pushError||null,sent,skipped,failed,purged,purge_held:purgeHeld,purge_failed:purgeFailed,closed,closure_failed:closureFailed};
  console.log(JSON.stringify({event:'pnc_worker_completed',correlation_id:correlation,...result}));
  return json(result);
});
