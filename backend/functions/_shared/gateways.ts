import { env, optionalEnv, parseResponse, remote, sha256 } from './http.ts';
import { AppError, canonicalJazzCash, constantTimeEqual, decimalToMinor, hmacHex, minorToDecimal, requireValue, safeGatewayUrl, verifyPaymentEvidence } from './domain.js';
const hosts={jazzcash:['sandbox.jazzcash.com.pk','payments.jazzcash.com.pk','payments1.jazzcash.com.pk'],easypaisa:['easypay.easypaisa.com.pk','easypaystg.easypaisa.com.pk','api.easypaisa.com.pk','staging-api.easypaisa.com.pk']};
function dateTime(date) { return new Date(date.getTime()+5*3600000).toISOString().replace(/[-T:]/g,'').slice(0,14); }
function pathValue(data,path) { return String(path).split('.').reduce((value,key)=>value?.[key],data); }
function expand(template,values) {
  if(Array.isArray(template)) return template.map(x=>expand(x,values));
  if(template && typeof template==='object') return Object.fromEntries(Object.entries(template).map(([k,v])=>[k,expand(v,values)]));
  if(typeof template==='string' && /^\{[a-z_]+\}$/.test(template)) { const key=template.slice(1,-1); requireValue(key in values,'INVALID_CONTRACT','A gateway contract placeholder is missing.',503); return values[key]; }
  return template;
}
export function contract(provider) {
  const source=optionalEnv(`${provider.toUpperCase()}_CONTRACT_JSON`);
  if(!source) throw new AppError('GATEWAY_CONTRACT_REQUIRED',`${provider==='jazzcash'?'JazzCash inquiry':'Easypaisa'} requires the approved merchant API contract before this operation is enabled.`,503);
  let c; try { c=JSON.parse(source); } catch { throw new AppError('INVALID_CONTRACT','The merchant API contract is unreadable.',503); }
  requireValue(c.approved===true && c.environment===env('PNC_ENVIRONMENT') && c.document_sha256?.match(/^[0-9a-f]{64}$/),
    'GATEWAY_CONTRACT_REQUIRED','Approve and bind the merchant API contract to this environment.',503);
  return c;
}
export function gatewayReady(provider,operation='initiate') {
  requireValue(['jazzcash','easypaisa'].includes(provider),'INVALID_PROVIDER','Choose JazzCash or Easypaisa.');
  requireValue(['sandbox','live'].includes(env('PNC_ENVIRONMENT')),'INVALID_ENVIRONMENT','Invalid payment environment.',503);
  const c=contract(provider);
  if(provider==='jazzcash' && operation==='initiate') {
    ['JAZZCASH_MERCHANT_ID','JAZZCASH_PASSWORD','JAZZCASH_INTEGRITY_SALT','JAZZCASH_WALLET_URL'].forEach(env);
    requireValue(c.wallet_version==='1.1'&&c.authentication==='jazzcash_hmac'&&c.initiate?.url===env('JAZZCASH_WALLET_URL'),
      'GATEWAY_CONTRACT_REQUIRED','The approved JazzCash wallet contract must match the configured version and endpoint.',503);
    safeGatewayUrl(env('JAZZCASH_WALLET_URL'),hosts.jazzcash);
  } else {
    requireValue(c[operation]?.url && c[operation]?.response,'GATEWAY_OPERATION_UNAVAILABLE','The merchant arrangement does not support this operation.',503);
    safeGatewayUrl(c[operation].url,hosts[provider]);
    if(c.authentication==='basic') {env(`${provider.toUpperCase()}_USERNAME`);env(`${provider.toUpperCase()}_PASSWORD`);}
    else if(c.authentication==='jazzcash_hmac') {['JAZZCASH_MERCHANT_ID','JAZZCASH_PASSWORD','JAZZCASH_INTEGRITY_SALT'].forEach(env);}
    else if(c.authentication==='rsa_sha256') {env(`${provider.toUpperCase()}_PRIVATE_KEY`);env(`${provider.toUpperCase()}_PARTNER_ID`);}
    else throw new AppError('INVALID_CONTRACT','Use the authentication method in the approved merchant contract.',503);
  }
}
export function gatewayCapabilities() {
  return ['jazzcash','easypaisa'].map(provider=>{
    try {gatewayReady(provider);gatewayReady(provider,'inquiry');return {provider,available:true};}
    catch(error){if(!(error instanceof AppError))throw error;return {provider,available:false,message:'This wallet is not currently enabled. Your payment record remains available.'};}
  });
}
function responseEvidence(provider,attempt,payload,mapping,authenticated=true) {
  const rawStatus=String(pathValue(payload,mapping.status));
  let status='unknown'; for(const candidate of ['paid','failed','pending','reversed']) if(mapping.values?.[candidate]?.map(String).includes(rawStatus)) status=candidate;
  const rawAmount=pathValue(payload,mapping.amount);
  const amount_minor=mapping.amount_unit==='minor'?Number(rawAmount):decimalToMinor(String(rawAmount));
  const evidence={provider,reference:String(pathValue(payload,mapping.reference)),amount_minor,currency:String(mapping.fixed_currency??pathValue(payload,mapping.currency)),
    environment:attempt.environment,status,authenticated,gateway_transaction_id:String(pathValue(payload,mapping.transaction_id)??''),response_code:rawStatus};
  evidence.status=verifyPaymentEvidence(attempt,evidence); return evidence;
}
async function contractOperation(provider,operation,attempt,input={}) {
  gatewayReady(provider,operation); const c=contract(provider),op=c[operation];
  const values={reference:attempt.reference,amount_minor:attempt.amount_minor,amount_decimal:minorToDecimal(attempt.amount_minor),currency:'PKR',
    phone:input.phone,email:input.email,store_id:optionalEnv('EASYPAISA_STORE_ID'),merchant_id:optionalEnv('JAZZCASH_MERCHANT_ID'),transaction_id:attempt.gateway_transaction_id??'',refund_reference:attempt.refund_reference??'',settlement_reference:input.settlement_reference??''};
  const request=expand(op.request,values); const headers={'Content-Type':'application/json'};
  if(c.authentication==='basic') headers.Authorization=`Basic ${btoa(`${env(`${provider.toUpperCase()}_USERNAME`)}:${env(`${provider.toUpperCase()}_PASSWORD`)}`)}`;
  else if(c.authentication==='jazzcash_hmac') {
    request.pp_MerchantID=env('JAZZCASH_MERCHANT_ID'); request.pp_Password=env('JAZZCASH_PASSWORD');
    request.pp_SecureHash=await hmacHex(canonicalJazzCash(request,env('JAZZCASH_INTEGRITY_SALT')),env('JAZZCASH_INTEGRITY_SALT'));
  } else if(c.authentication==='rsa_sha256') {
    // Partner-provided RSA contract: sign exactly the configured canonical
    // field list, not an invented ordering or speculative gateway format.
    requireValue(Array.isArray(op.signature_fields),'INVALID_CONTRACT','RSA canonical fields are required.',503);
    const privatePem=env(`${provider.toUpperCase()}_PRIVATE_KEY`).replace(/-----[^-]+-----/g,'').replace(/\s/g,'');
    const key=await crypto.subtle.importKey('pkcs8',Uint8Array.from(atob(privatePem),x=>x.charCodeAt(0)),{name:'RSASSA-PKCS1-v1_5',hash:'SHA-256'},false,['sign']);
    const canonical=op.signature_fields.map(k=>String(pathValue(request,k))).join(op.signature_separator??'');
    const signature=await crypto.subtle.sign('RSASSA-PKCS1-v1_5',key,new TextEncoder().encode(canonical));
    headers[op.signature_header??'X-Signature']=btoa(String.fromCharCode(...new Uint8Array(signature)));
    headers[op.partner_id_header??'X-Partner-ID']=env(`${provider.toUpperCase()}_PARTNER_ID`);
  } else throw new AppError('INVALID_CONTRACT','Use the authentication method in the approved merchant contract.',503);
  const payload=await parseResponse(await remote(safeGatewayUrl(op.url,hosts[provider]),{method:'POST',headers,body:JSON.stringify(request)},45000));
  // A request-accepted status is never treated as paid. The approved response
  // mapping must describe the bank's actual transaction status and identifiers.
  if(op.response.hash_field) {
    requireValue(provider==='jazzcash','INVALID_CONTRACT','Configure the supported response verification method.',503);
    const expected=await hmacHex(canonicalJazzCash(payload,env('JAZZCASH_INTEGRITY_SALT')),env('JAZZCASH_INTEGRITY_SALT'));
    requireValue(constantTimeEqual(expected,String(pathValue(payload,op.response.hash_field)).toUpperCase()),'INVALID_GATEWAY_SIGNATURE','The gateway response signature is invalid.',502);
  }
  return {...responseEvidence(provider,attempt,payload,op.response),evidence_digest:await sha256(JSON.stringify(payload))};
}
export async function initiate(provider,attempt,input) {
  requireValue(attempt.environment===env('PNC_ENVIRONMENT'),'ENVIRONMENT_MISMATCH','The database and gateway environments differ.',503);
  gatewayReady(provider);
  requireValue(/^03\d{9}$/.test(input.phone??''),'INVALID_WALLET','Enter an eleven-digit Pakistani mobile wallet number.');
  if(provider==='easypaisa') return contractOperation(provider,'initiate',attempt,input);
  requireValue(/^\d{6}$/.test(input.cnic_last6??''),'INVALID_CNIC','JazzCash requires the last six digits of the wallet holder’s CNIC.');
  const fields={pp_Language:'EN',pp_MerchantID:env('JAZZCASH_MERCHANT_ID'),pp_SubMerchantID:'',pp_Password:env('JAZZCASH_PASSWORD'),
    pp_TxnRefNo:attempt.reference,pp_MobileNumber:input.phone,pp_CNIC:input.cnic_last6,pp_Amount:String(attempt.amount_minor),pp_DiscountedAmount:'',pp_TxnCurrency:'PKR',
    pp_TxnDateTime:dateTime(new Date()),pp_BillReference:attempt.reference,pp_Description:'Park N Charge completed service or cancellation fine',pp_TxnExpiryDateTime:dateTime(new Date(Date.now()+15*60000)),ppmpf_1:'',ppmpf_2:'',ppmpf_3:'',ppmpf_4:'',ppmpf_5:''};
  const salt=env('JAZZCASH_INTEGRITY_SALT'); fields.pp_SecureHash=await hmacHex(canonicalJazzCash(fields,salt),salt);
  const payload=await parseResponse(await remote(safeGatewayUrl(env('JAZZCASH_WALLET_URL'),hosts.jazzcash),{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(fields)},45000));
  return jazzCashCallback(attempt,payload);
}
export async function jazzCashCallback(attempt,payload) {
  const salt=env('JAZZCASH_INTEGRITY_SALT'); const expected=await hmacHex(canonicalJazzCash(payload,salt),salt);
  requireValue(constantTimeEqual(expected,String(payload.pp_SecureHash??'').toUpperCase()),'INVALID_GATEWAY_SIGNATURE','The JazzCash result signature is invalid.',403);
  // Only documented success code 000 proves a successful wallet payment.
  // Non-success results remain unknown until the approved inquiry contract
  // identifies a terminal failure; an ambiguous response cannot enable retry.
  const evidence={provider:'jazzcash',reference:payload.pp_TxnRefNo,amount_minor:Number(payload.pp_Amount),currency:payload.pp_TxnCurrency,
    environment:attempt.environment,status:payload.pp_ResponseCode==='000'?'paid':'unknown',authenticated:true,
    gateway_transaction_id:String(payload.pp_RetrievalReferenceNo??payload.pp_AuthCode??''),response_code:payload.pp_ResponseCode,evidence_digest:await sha256(JSON.stringify(payload))};
  evidence.status=verifyPaymentEvidence(attempt,evidence); return evidence;
}
export function reconcile(provider,attempt) { return contractOperation(provider,'inquiry',attempt); }
export function requestRefund(provider,attempt) { return contractOperation(provider,'refund',attempt); }
