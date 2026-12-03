import { AppError, constantTimeEqual, requireValue } from './domain.js';
export function env(name) { const value = Deno.env.get(name); if (!value) throw new AppError('SERVICE_NOT_CONFIGURED', 'This operation has not been configured by the service owner. Please try again later or report the issue.',503); return value; }
export function optionalEnv(name) { return Deno.env.get(name) ?? ''; }
export const cors = {'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, x-client-info, apikey, content-type, x-cron-secret','Access-Control-Allow-Methods':'POST, GET, OPTIONS'};
export function json(value, status=200) { return new Response(JSON.stringify(value),{status,headers:{...cors,'Content-Type':'application/json','Cache-Control':'no-store'}}); }
export function bearer(req) { const token=req.headers.get('Authorization')?.match(/^Bearer ([^\s]+)$/i)?.[1]; requireValue(token,'AUTH_REQUIRED','Sign in to continue.',401); return token; }
export async function remote(url, options={}, timeout=15000) {
  const controller=new AbortController();
  const timer=setTimeout(()=>controller.abort(),timeout);
  try {
    const response=await fetch(url,{...options,signal:controller.signal,redirect:'error'});
    // Keep the abort deadline active while reading the full response body (#49),
    // and preserve null bodies for null-body HTTP statuses (101, 204, 205, 304).
    const nullBody=[101,204,205,304].includes(response.status);
    const bodyText=nullBody?null:await response.text();
    const headers=new Headers(response.headers);
    return new Response(bodyText,{status:response.status,statusText:response.statusText,headers});
  } finally {
    clearTimeout(timer);
  }
}
export async function parseResponse(response) {
  const body=await response.text(); let value;
  try { value=JSON.parse(body); } catch { throw new AppError('INVALID_SERVICE_RESPONSE','The service returned an unreadable response.',502); }
  if (!response.ok) {
    // Auth's raw API uses a numeric HTTP `code` and a string `error_code`.
    // PostgREST uses a string `code`; keep both in the client error contract.
    const code=[value?.error_code,value?.code].find(x=>typeof x==='string' && x.length>0)??'SERVICE_ERROR';
    const message=[value?.message,value?.msg].find(x=>typeof x==='string' && x.length>0)??'The service rejected the operation.';
    throw new AppError(code,message,response.status);
  }
  return value;
}
export async function actor(req) {
  const token=bearer(req);
  const user=await parseResponse(await remote(`${env('SUPABASE_URL')}/auth/v1/user`,{headers:{apikey:env('SUPABASE_ANON_KEY'),Authorization:`Bearer ${token}`}}));
  requireValue(user.id && user.email_confirmed_at,'EMAIL_NOT_VERIFIED','Verify your email before continuing.',403);
  return {token,user};
}
export async function rpc(token,name,args) {
  return await parseResponse(await remote(`${env('SUPABASE_URL')}/rest/v1/rpc/${name}`,{method:'POST',headers:{apikey:env('SUPABASE_ANON_KEY'),Authorization:`Bearer ${token}`,'Content-Type':'application/json'},body:JSON.stringify(args)}));
}
export function read(token,action,data={}) { return rpc(token,'pnc_read',{p_action:action,p_data:data}); }
export function mutate(token,action,data={},requestId=crypto.randomUUID(),correlationId=null) {
  const payload=correlationId?{...data,_correlation_id:correlationId}:data;
  return rpc(token,'pnc_mutate',{p_action:action,p_data:payload,p_request_id:requestId});
}
export async function system(action,data={},correlationId=null) {
  const key=env('SUPABASE_SERVICE_ROLE_KEY');
  const payload=correlationId?{...data,correlation_id:correlationId}:data;
  return await parseResponse(await remote(`${env('SUPABASE_URL')}/rest/v1/rpc/pnc_system`,{method:'POST',headers:{apikey:key,Authorization:`Bearer ${key}`,'Content-Type':'application/json'},body:JSON.stringify({p_action:action,p_data:payload})}));
}
export async function adminRequest(req) { const result=await actor(req); await read(result.token,'admin_dashboard'); return result; }
export async function body(req,max=65536) {
  const source=await req.text(); requireValue(source.length<=max,'REQUEST_TOO_LARGE','The request is too large.',413);
  let value; try { value=JSON.parse(source); } catch { throw new AppError('INVALID_JSON','The request is not valid JSON.'); }
  requireValue(value && typeof value==='object' && !Array.isArray(value),'INVALID_REQUEST','Invalid request.'); return value;
}
export function cron(req) { requireValue(constantTimeEqual(req.headers.get('x-cron-secret')??'',env('PNC_CRON_SECRET')),'FORBIDDEN','A scheduler credential is required.',403); }
export async function sha256(value) { const bytes=typeof value==='string'?new TextEncoder().encode(value):value; return [...new Uint8Array(await crypto.subtle.digest('SHA-256',bytes))].map(x=>x.toString(16).padStart(2,'0')).join(''); }
export function serve(handler) {
  Deno.serve(async req=>{
    if(req.method==='OPTIONS') return new Response(null,{status:204,headers:cors});
    const correlation=crypto.randomUUID();
    try { return await handler(req,correlation); }
    catch(error) {
      const known=error instanceof AppError;
      // Log only codes and correlation IDs, never tokens, evidence or gateway bodies.
      console.error(JSON.stringify({correlation_id:correlation,code:known?error.code:'INTERNAL_ERROR',at:new Date().toISOString()}));
      return json({error:{code:known?error.code:'INTERNAL_ERROR',message:known?error.message:'The operation could not be completed. Please retry or open a report.',correlation_id:correlation}},known?error.status:500);
    }
  });
}
