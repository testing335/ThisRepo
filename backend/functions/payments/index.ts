import { actor, adminRequest, body, env, json, mutate, read, serve, system } from '../_shared/http.ts';
import { gatewayCapabilities, gatewayReady, initiate, jazzCashCallback, reconcile, requestRefund } from '../_shared/gateways.ts';
import { AppError, requireValue, uuid } from '../_shared/domain.js';
serve(async (req, correlation)=>{
  if(new URL(req.url).searchParams.get('callback')==='jazzcash') {
    requireValue(req.method==='POST','INVALID_CALLBACK','The gateway callback must use POST.',405);
    const payload=req.headers.get('Content-Type')?.includes('application/json')?await body(req):Object.fromEntries(await req.formData());
    const attempt=await system('payment_lookup',{reference:payload.pp_TxnRefNo},correlation); requireValue(attempt,'UNKNOWN_PAYMENT','Unknown payment reference.',404);
    const evidence=await jazzCashCallback(attempt,payload); const saved=await system('payment_verified',{id:attempt.id,...evidence},correlation);
    return json({reference:attempt.reference,status:saved.status});
  }
  const data=await body(req); const administrative=['admin_reconcile','refund'].includes(data.action);
  const {token,user}=administrative?await adminRequest(req):await actor(req);
  if(data.action==='capabilities') {
    await read(token,'me');
    return json({gateways:gatewayCapabilities()});
  }
  if(data.action==='initiate') {
    gatewayReady(data.provider);
    requireValue(/^03\d{9}$/.test(data.phone??''),'INVALID_WALLET','Enter an eleven-digit Pakistani mobile wallet number.');
    if(data.provider==='jazzcash') requireValue(/^\d{6}$/.test(data.cnic_last6??''),'INVALID_CNIC','Enter the last six digits of the wallet holder’s CNIC.');
    const context=await read(token,'payment_context',{id:uuid(data.obligation_id)});
    requireValue(context.status==='due','PAYMENT_NOT_DUE','This payment is no longer due.',409);
    const started=await mutate(token,'start_payment',{obligation_id:context.id,provider:data.provider},uuid(data.request_id),correlation);
    const attempt=await system('claim_gateway_operation',{id:started.id,operation:'initiate'},correlation);
    if(!attempt.claimed) return json({attempt_id:attempt.id,status:attempt.status,environment:attempt.environment,reconciliation_required:['pending','unknown','initiated'].includes(attempt.status)});
    try {
      const evidence=await initiate(data.provider,attempt,{phone:data.phone,cnic_last6:data.cnic_last6,email:context.email});
      const saved=await system('payment_verified',{id:attempt.id,...evidence},correlation);
      return json({attempt_id:attempt.id,status:saved.status,environment:attempt.environment});
    } catch(error) {
      await system('payment_unknown',{id:attempt.id,response_code:error instanceof AppError?error.code:'GATEWAY_TIMEOUT'},correlation);
      // Initiation may have reached the bank. Never silently submit it twice.
      return json({attempt_id:attempt.id,status:'unknown',environment:attempt.environment,reconciliation_required:true,message:'The gateway outcome is not yet confirmed. Check this payment instead of starting another charge.'},202);
    }
  }
  requireValue(['status','admin_reconcile','refund'].includes(data.action),'INVALID_ACTION','Unsupported payment operation.');
  const context=await read(token,administrative?'admin_payment':'payment_attempt',{id:uuid(data.attempt_id)});
  let attempt=await system('payment_lookup',{id:context.id},correlation); requireValue(attempt,'UNKNOWN_PAYMENT','Unknown payment reference.',404);
  if(data.action==='status' && ['paid','failed','reversed'].includes(attempt.status) && attempt.refund_state!=='pending') return json({attempt_id:attempt.id,status:attempt.status,environment:attempt.environment});
  gatewayReady(attempt.provider,data.action==='refund'?'refund':'inquiry');
  if(data.action==='refund') {
    await mutate(token,'request_refund',{id:attempt.id,reason:data.reason},uuid(data.request_id),correlation);
    attempt=await system('claim_gateway_operation',{id:attempt.id,operation:'refund'},correlation);
    if(!attempt.claimed) return json({attempt_id:attempt.id,status:attempt.status,refund_state:attempt.refund_state,environment:attempt.environment,reconciliation_required:true});
  }
  const evidence=data.action==='refund'?await requestRefund(attempt.provider,attempt):await reconcile(attempt.provider,attempt);
  const saved=await system('payment_verified',{id:attempt.id,...evidence},correlation);
  return json({attempt_id:attempt.id,status:saved.status,environment:attempt.environment,actor_id:administrative?user.id:undefined});
});
