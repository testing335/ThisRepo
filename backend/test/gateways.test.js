import test from 'node:test';
import assert from 'node:assert/strict';
import {canonicalJazzCash,hmacHex} from '../functions/_shared/domain.js';
import {jazzCashCallback,contract,gatewayReady,gatewayCapabilities,reconcile} from '../functions/_shared/gateways.ts';
const settings=new Map([['PNC_ENVIRONMENT','sandbox'],['JAZZCASH_INTEGRITY_SALT','TEST-SALT-NOT-A-CREDENTIAL']]);
globalThis.Deno={env:{get:key=>settings.get(key)}};
const attempt={provider:'jazzcash',reference:'TEST123',amount_minor:10001,environment:'sandbox',status:'pending'};
async function signed(code='000'){
  const f={pp_ResponseCode:code,pp_TxnRefNo:attempt.reference,pp_Amount:String(attempt.amount_minor),pp_TxnCurrency:'PKR',pp_RetrievalReferenceNo:'TEST-BANK-ID'};
  return {...f,pp_SecureHash:await hmacHex(canonicalJazzCash(f,settings.get('JAZZCASH_INTEGRITY_SALT')),settings.get('JAZZCASH_INTEGRITY_SALT'))};
}
test('signed wallet result verifies and creates a digest',async()=>{
  const result=await jazzCashCallback(attempt,await signed());assert.equal(result.status,'paid');assert.equal(result.gateway_transaction_id,'TEST-BANK-ID');assert.match(result.evidence_digest,/^[a-f0-9]{64}$/);
});
test('tampering and reference substitution fail verification',async()=>{
  const result=await signed();await assert.rejects(jazzCashCallback(attempt,{...result,pp_Amount:'2'}),/signature is invalid/);
  await assert.rejects(jazzCashCallback({...attempt,reference:'OTHER'},result),/does not match/);
});
test('non-success and request-accepted wallet responses remain unknown',async()=>{
  for(const code of ['124','999','accepted','0'])assert.equal((await jazzCashCallback(attempt,await signed(code))).status,'unknown');
});
test('merchant contract is mandatory and bound to environment and provenance',()=>{
  assert.throws(()=>contract('easypaisa'),/approved merchant API contract/);settings.set('EASYPAISA_CONTRACT_JSON','not JSON');assert.throws(()=>contract('easypaisa'),/unreadable/);
  settings.set('EASYPAISA_CONTRACT_JSON',JSON.stringify({approved:true,environment:'live',document_sha256:'a'.repeat(64)}));assert.throws(()=>contract('easypaisa'),/environment/);
  settings.set('EASYPAISA_CONTRACT_JSON',JSON.stringify({approved:true,environment:'sandbox',document_sha256:'a'.repeat(64)}));assert.equal(contract('easypaisa').environment,'sandbox');assert.throws(()=>gatewayReady('easypaisa'),/does not support/);assert.throws(()=>gatewayReady('unknown'),/Choose JazzCash/);
});
test('inquiry proves amount and reference and distinguishes accepted from paid',async()=>{
  const c={approved:true,environment:'sandbox',document_sha256:'a'.repeat(64),authentication:'basic',inquiry:{url:'https://easypaystg.easypaisa.com.pk/contract-test-only',request:{reference:'{reference}'},response:{status:'state',reference:'ref',amount:'amount',amount_unit:'minor',currency:'currency',transaction_id:'bank',values:{paid:['SETTLED'],pending:['ACCEPTED'],failed:['FAILED'],reversed:['REVERSED']}}}};
  settings.set('EASYPAISA_CONTRACT_JSON',JSON.stringify(c));settings.set('EASYPAISA_USERNAME','TEST-ONLY');settings.set('EASYPAISA_PASSWORD','TEST-ONLY');
  const original=globalThis.fetch;let payload={state:'ACCEPTED',ref:attempt.reference,amount:10001,currency:'PKR',bank:'TEST-ID'};
  globalThis.fetch=async()=>new Response(JSON.stringify(payload));
  try{
    const a={...attempt,provider:'easypaisa'};assert.equal((await reconcile('easypaisa',a)).status,'pending');payload={...payload,state:'SETTLED'};assert.equal((await reconcile('easypaisa',a)).status,'paid');
    payload={...payload,amount:10000};await assert.rejects(reconcile('easypaisa',a),/does not match/);payload={...payload,amount:10001,state:'NEW_UNDOCUMENTED_CODE'};assert.equal((await reconcile('easypaisa',a)).status,'unknown');
  }finally{globalThis.fetch=original;}
});
test('wallet readiness requires the approved JazzCash contract and exact configured endpoint',()=>{
  const names=['JAZZCASH_MERCHANT_ID','JAZZCASH_PASSWORD','JAZZCASH_WALLET_URL','JAZZCASH_CONTRACT_JSON'];
  const previous=names.map(name=>settings.get(name));
  try{
    settings.set('JAZZCASH_MERCHANT_ID','TEST-ONLY');settings.set('JAZZCASH_PASSWORD','TEST-ONLY');
    settings.set('JAZZCASH_WALLET_URL','https://sandbox.jazzcash.com.pk/contract-test-only');
    settings.delete('JAZZCASH_CONTRACT_JSON');assert.throws(()=>gatewayReady('jazzcash'),/approved merchant API contract/);
    const c={approved:true,environment:'sandbox',document_sha256:'a'.repeat(64),wallet_version:'1.1',authentication:'jazzcash_hmac',initiate:{url:'https://sandbox.jazzcash.com.pk/other-test-only'}};
    settings.set('JAZZCASH_CONTRACT_JSON',JSON.stringify(c));assert.throws(()=>gatewayReady('jazzcash'),/must match/);
    c.initiate.url=settings.get('JAZZCASH_WALLET_URL');settings.set('JAZZCASH_CONTRACT_JSON',JSON.stringify(c));
    assert.doesNotThrow(()=>gatewayReady('jazzcash'));
    assert.equal(gatewayCapabilities().find(x=>x.provider==='jazzcash').available,false,'Inquiry support is also required before enabling payment.');
  }finally{names.forEach((name,i)=>previous[i]===undefined?settings.delete(name):settings.set(name,previous[i]));}
});
