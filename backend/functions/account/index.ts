import { actor, body, env, json, mutate, parseResponse, remote, serve, system } from '../_shared/http.ts';
import { requireValue, uuid } from '../_shared/domain.js';
serve(async (req, correlation)=>{
  const {token,user}=await actor(req); const data=await body(req);
  requireValue(data.action==='close','INVALID_ACTION','Unsupported account operation.');
  const state=await system('account_state',{user_id:user.id},correlation);
  const requested=state.state==='active'?await mutate(token,'request_closure',{},uuid(data.request_id),correlation):{resumed:true};
  const key=env('SUPABASE_SERVICE_ROLE_KEY');
  // Account state blocks data access immediately; finalisation deletes live
  // sessions as well. The scheduler retries a partially finished closure.
  await parseResponse(await remote(`${env('SUPABASE_URL')}/auth/v1/admin/users/${user.id}`,{method:'PUT',headers:{apikey:key,Authorization:`Bearer ${key}`,'Content-Type':'application/json'},body:JSON.stringify({ban_duration:'876000h'})}));
  await system('close_account',{user_id:user.id},correlation);
  return json({...requested,closed:true});
});
