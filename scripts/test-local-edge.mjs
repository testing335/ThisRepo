import assert from 'node:assert/strict';
import {randomBytes,randomUUID} from 'node:crypto';
import {spawnSync} from 'node:child_process';

// Local-only integration. No hosted credentials or merchant calls are accepted.
const help=spawnSync('supabase',['status','--help'],{encoding:'utf8'});
assert.equal(help.status,0,'Supabase status help must be available.');
assert.match(help.stdout,/--output/,'This CLI must support structured status output.');
const status=spawnSync('supabase',['status','--output','json'],{encoding:'utf8'});
assert.equal(status.status,0,'The isolated local Supabase stack must be running.');
const config=JSON.parse(status.stdout);
const url=new URL(config.API_URL);
assert.ok(['localhost','127.0.0.1','[::1]'].includes(url.hostname),'Hosted API URLs are refused.');
assert.equal(url.protocol,'http:');
assert.ok(config.ANON_KEY&&config.SERVICE_ROLE_KEY,'Local test API keys are required.');
async function request(path,body,token){
  const response=await fetch(new URL(path,url),{method:'POST',signal:AbortSignal.timeout(20000),
    headers:{apikey:config.ANON_KEY,'Content-Type':'application/json',...(token?{Authorization:`Bearer ${token}`}:{})},
    body:JSON.stringify(body)});
  return {status:response.status,body:response.status===204?null:await response.json()};
}
let ready=false;
for(let i=0;i<30;i++){
  try{const r=await request('/functions/v1/payments',{action:'capabilities'});if(r.status===401){ready=true;break;}}catch{}
  await new Promise(resolve=>setTimeout(resolve,1000));
}
assert.ok(ready,'The actual local payments Edge must reject anonymous requests with 401.');
const email=`edge-${randomUUID()}@pnc-test.invalid`,password=randomBytes(24).toString('hex');
const created=await fetch(new URL('/auth/v1/admin/users',url),{method:'POST',signal:AbortSignal.timeout(20000),
  headers:{apikey:config.SERVICE_ROLE_KEY,Authorization:`Bearer ${config.SERVICE_ROLE_KEY}`,'Content-Type':'application/json'},
  body:JSON.stringify({email,password,email_confirm:true,user_metadata:{display_name:'Local Edge fixture',terms_accepted:true,terms_version:'2026-12-02',privacy_version:'2026-12-02'}})});
assert.equal(created.status,200,'The isolated test account must be created.');
const auth=await request('/auth/v1/token?grant_type=password',{email,password});
assert.equal(auth.status,200,'A real local Auth session must be issued.');
const token=auth.body.access_token;
assert.ok(token&&auth.body.user?.id);
const capabilities=await request('/functions/v1/payments',{action:'capabilities'},token);
assert.equal(capabilities.status,200,'Verified Auth session and live database session must pass.');
assert.deepEqual(capabilities.body.gateways.map(x=>({provider:x.provider,available:x.available})),[
  {provider:'jazzcash',available:false},{provider:'easypaisa',available:false}]);
assert.ok(!JSON.stringify(capabilities.body).includes(config.SERVICE_ROLE_KEY),'No server credential may be returned.');
const denied=await request('/functions/v1/payments',{action:'capabilities'},'invalid-test-token');
assert.ok([401,403].includes(denied.status),'Invalid user tokens must be rejected.');
assert.equal(typeof denied.body.error?.code,'string','Invalid tokens must produce the guarded authentication error envelope.');
assert.ok(!Object.hasOwn(denied.body,'gateways'),'Invalid tokens must never receive wallet capabilities.');
const logout=await request('/auth/v1/logout',{scope:'global'},token);
assert.equal(logout.status,204,'Local test sessions must be revoked.');
const revoked=await request('/functions/v1/payments',{action:'capabilities'},token);
assert.ok([401,403].includes(revoked.status),'A revoked session must lose Edge access immediately.');
console.log('Local Edge integration passed: anonymous/invalid/revoked access denied; real verified login accepted; unavailable wallets fail closed; no server credentials returned.');
