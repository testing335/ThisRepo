import { actor, body, env, json, optionalEnv, parseResponse, read, remote, serve, sha256, system } from '../_shared/http.ts';
import { AppError, fileType, requireValue, uuid } from '../_shared/domain.js';
serve(async (req, correlation)=>{
  const {token,user}=await actor(req);
  if(req.headers.get('Content-Type')?.startsWith('multipart/form-data')) {
    requireValue(Number(req.headers.get('Content-Length')??0)<=12*1024*1024,'REQUEST_TOO_LARGE','Choose a file up to 10 MB.',413);
    const form=await req.formData(); const file=form.get('file');
    requireValue(form.get('consent')==='true','CONSENT_REQUIRED','Consent to private verification is required before uploading evidence.');
    requireValue(file instanceof File,'FILE_REQUIRED','Choose an evidence file.');
    requireValue(file.size>0&&file.size<=10*1024*1024,'INVALID_FILE_SIZE','Choose a non-empty file up to 10 MB.');
    const entity_type=String(form.get('entity_type')??''); const entity_id=uuid(String(form.get('entity_id')??'')); const category=String(form.get('category')??'');
    requireValue(['identity','resource','permission','supporting','photo'].includes(category),'INVALID_CATEGORY','Choose a permitted attachment category.');
    if(entity_type==='listing') requireValue(category==='photo','INVALID_CATEGORY','Listing attachments must be resource photos.');
    await read(token,'upload_context',{entity_type,entity_id});
    const bytes=new Uint8Array(await file.arrayBuffer()); const mime=fileType(bytes,file.type);
    const scanner=optionalEnv('PNC_FILE_SCANNER_URL');
    // Live evidence must pass the configured scanning service. Development has
    // magic-byte checks, but this is never represented as malware scanning.
    if(env('PNC_ENVIRONMENT')==='live' && !scanner) throw new AppError('SCANNER_NOT_CONFIGURED','Verification file scanning is not configured.',503);
    if(scanner) {
      requireValue(new URL(scanner).protocol==='https:','INVALID_SCANNER','File scanning requires HTTPS.',503);
      const scan=await parseResponse(await remote(scanner,{method:'POST',headers:{Authorization:`Bearer ${env('PNC_FILE_SCANNER_TOKEN')}`,'Content-Type':mime},body:bytes},30000));
      requireValue(scan.clean===true,'UNSAFE_FILE','The file did not pass the security scan.');
    }
    const file_id=crypto.randomUUID(); const path=`${user.id}/${file_id}`; const key=env('SUPABASE_SERVICE_ROLE_KEY');
    await parseResponse(await remote(`${env('SUPABASE_URL')}/storage/v1/object/pnc-private/${path}`,{method:'POST',headers:{apikey:key,Authorization:`Bearer ${key}`,'Content-Type':mime,'x-upsert':'false'},body:bytes},30000));
    try {
      const saved=await system('record_file',{file_id,owner_id:user.id,entity_type,entity_id,category,path,mime_type:mime,size_bytes:bytes.length,sha256:await sha256(bytes),scan_status:'clean'},correlation);
      return json(saved,201);
    } catch(error) {
      // Serialize abort/reconciliation under the file_id advisory lock (#57):
      // if record_file already committed, preserve the object; otherwise record an
      // abort tombstone so any in-flight record_file rolls back before Storage DELETE.
      let shouldDelete=false;
      try {
        const abort=await system('abort_file_upload',{file_id},correlation);
        shouldDelete=Boolean(abort?.should_delete);
      } catch(_) { shouldDelete=false; }
      if(shouldDelete) {
        const del=await remote(`${env('SUPABASE_URL')}/storage/v1/object/pnc-private`,{method:'DELETE',headers:{apikey:key,Authorization:`Bearer ${key}`,'Content-Type':'application/json'},body:JSON.stringify({prefixes:[path]})});
        if(!del.ok) console.error(JSON.stringify({correlation_id:correlation,code:'COMPENSATING_DELETE_FAILED',file_id}));
      }
      throw error;
    }
  }
  const data=await body(req); const access=await read(token,'file_access',{id:uuid(data.id),purpose:data.purpose}); const key=env('SUPABASE_SERVICE_ROLE_KEY');
  const signed=await parseResponse(await remote(`${env('SUPABASE_URL')}/storage/v1/object/sign/pnc-private/${access.path}`,{method:'POST',headers:{apikey:key,Authorization:`Bearer ${key}`,'Content-Type':'application/json'},body:JSON.stringify({expiresIn:60})}));
  return json({url:`${env('SUPABASE_URL')}/storage/v1${signed.signedURL}`,mime_type:access.mime_type,expires_in:60});
});
