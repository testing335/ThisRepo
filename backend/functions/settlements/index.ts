import { adminRequest, body, env, json, parseResponse, read, remote, serve, sha256, system } from '../_shared/http.ts';
import { decimalToMinor, requireValue, safeGatewayUrl, text, uuid } from '../_shared/domain.js';
const hosts=['sandbox.jazzcash.com.pk','payments.jazzcash.com.pk','payments1.jazzcash.com.pk','easypay.easypaisa.com.pk','easypaystg.easypaisa.com.pk','api.easypaisa.com.pk','staging-api.easypaisa.com.pk'];
function value(payload,path){return String(path).split('.').reduce((v,k)=>v?.[k],payload);}
serve(async (req, correlation)=>{
  const {token,user}=await adminRequest(req);const data=await body(req),provider_id=uuid(data.provider_id),reference=text(data.reference,3,200);
  const context=await read(token,'admin_settlement_context',{provider_id});requireValue(context.destination?.recipient_reference,'DESTINATION_REQUIRED','Approve the provider’s merchant settlement destination first.',409);
  const c=JSON.parse(env('PNC_SETTLEMENT_CONTRACT_JSON'));
  requireValue(c.approved===true&&c.environment===env('PNC_ENVIRONMENT')&&/^[a-f0-9]{64}$/.test(c.document_sha256??''),'SETTLEMENT_CONTRACT_REQUIRED','An approved merchant settlement inquiry contract is required.',503);
  const selected=context.earnings.filter(e=>data.earning_ids?.includes(e.id));requireValue(selected.length>0&&selected.length===data.earning_ids.length&&new Set(data.earning_ids).size===selected.length,'INVALID_EARNINGS','Choose unique unsettled earnings from this provider.');
  const amount=selected.reduce((sum,e)=>sum+Number(e.net_minor),0);requireValue(Number.isSafeInteger(amount),'INVALID_AMOUNT','Invalid settlement total.');
  const template=JSON.stringify(c.request).replaceAll('"{reference}"',JSON.stringify(reference)).replaceAll('"{recipient_reference}"',JSON.stringify(context.destination.recipient_reference));
  requireValue(c.authentication==='basic','SETTLEMENT_AUTH_UNSUPPORTED','Use the implemented and approved Basic-auth merchant inquiry contract.',503);
  const payload=await parseResponse(await remote(safeGatewayUrl(c.url,hosts),{method:'POST',headers:{'Content-Type':'application/json',Authorization:`Basic ${btoa(`${env('PNC_SETTLEMENT_USERNAME')}:${env('PNC_SETTLEMENT_PASSWORD')}`)}`},body:template},30000));
  const mapping=c.response;const rawStatus=String(value(payload,mapping.status));
  requireValue(mapping.settled_values?.map(String).includes(rawStatus),'SETTLEMENT_NOT_CONFIRMED','The merchant has not confirmed this settlement. No funds are marked settled.',409);
  const received=mapping.amount_unit==='minor'?Number(value(payload,mapping.amount)):decimalToMinor(String(value(payload,mapping.amount)));
  requireValue(String(value(payload,mapping.reference))===reference&&String(value(payload,mapping.recipient_reference))===context.destination.recipient_reference&&String(value(payload,mapping.currency))==='PKR'&&received===amount,'SETTLEMENT_MISMATCH','Settlement evidence does not match the recipient, reference, currency and selected earnings.',409);
  const result=await system('record_settlement',{provider_id,reference,recipient_reference:context.destination.recipient_reference,amount_minor:amount,currency:'PKR',environment:c.environment,earning_ids:data.earning_ids,status:'settled',authenticated:true,evidence_digest:await sha256(JSON.stringify(payload)),actor_id:user.id},correlation);return json(result);
});
