import test from 'node:test';
import assert from 'node:assert/strict';
import {createHmac} from 'node:crypto';
import {AppError,integer,text,uuid,priceForInterval,feeBreakdown,maximumOccupancy,directPaymentStatus,verifyPaymentEvidence,moderationReason,fileType,safeGatewayUrl,canonicalJazzCash,hmacHex,constantTimeEqual,htmlEscape,minorToDecimal,decimalToMinor} from '../functions/_shared/domain.js';
const rejects=(fn,code)=>assert.throws(fn,e=>e instanceof AppError&&e.code===code);
test('input identifiers, bounds and trimmed text',()=>{
  assert.equal(text('  valid  '),'valid');assert.equal(integer(3,1,3),3);assert.equal(uuid('a4b658e1-2718-48e1-9467-c33ceaa584ef'),'a4b658e1-2718-48e1-9467-c33ceaa584ef');
  for(const n of [NaN,Infinity,1.1,-1,Number.MAX_SAFE_INTEGER+1])rejects(()=>integer(n),'INVALID_INTEGER');
  rejects(()=>text(' '),'INVALID_TEXT');rejects(()=>text('long',1,2),'INVALID_TEXT');rejects(()=>uuid('copy-of-id'),'INVALID_ID');
});
test('time prices use paisa and round partial units up',()=>{
  const start='2026-10-06T05:00:00Z';
  assert.equal(priceForInterval(999,60,start,'2026-10-06T06:00:00Z'),999);
  assert.equal(priceForInterval(999,60,start,'2026-10-06T06:00:00.001Z'),1998);
  assert.equal(priceForInterval(1,15,start,'2026-10-06T05:00:00.001Z'),1);
  assert.equal(priceForInterval(123,1440,start,'2026-10-13T05:00:00Z'),861);
  for(const end of [start,'invalid','2026-10-05T05:00:00Z','2026-10-13T05:00:00.001Z'])rejects(()=>priceForInterval(100,60,start,end),'INVALID_INTERVAL');
  rejects(()=>priceForInterval(0,60,start,'2026-10-06T06:00:00Z'),'INVALID_INTEGER');
});
test('provider fees round half up and conserve money across 1,626 combinations',()=>{
  assert.deepEqual(feeBreakdown(101,5000),{gross_minor:101,fee_minor:51,net_minor:50,currency:'PKR'});
  assert.equal(feeBreakdown(9999999999,3333).fee_minor,3333000000);
  for(let gross=0;gross<10000;gross+=37)for(const bp of [0,1,4999,5000,9999,10000]){
    const r=feeBreakdown(gross,bp);assert.equal(r.fee_minor+r.net_minor,gross);assert(r.fee_minor>=0&&r.net_minor>=0);
    assert.equal(r.fee_minor,Number((BigInt(gross)*BigInt(bp)+5000n)/10000n));
  }
  rejects(()=>feeBreakdown(100,10001),'INVALID_INTEGER');
});
const instant=n=>new Date(Date.UTC(2026,9,6,0,n)).toISOString();
const claim=(a,b,quantity=1,extra={})=>({starts_at:instant(a),ends_at:instant(b),quantity,status:'confirmed',...extra});
test('capacity uses peak simultaneous demand, and adjacent intervals share capacity',()=>{
  assert.equal(maximumOccupancy([claim(0,30),claim(30,60)],instant(0),instant(60)),1);
  assert.equal(maximumOccupancy([claim(0,45),claim(30,60),claim(45,90)],instant(0),instant(90)),2);
  assert.equal(maximumOccupancy([claim(0,60,3),claim(20,40,2)],instant(10),instant(50)),5);
  assert.equal(maximumOccupancy([claim(0,60)],instant(60),instant(90)),0);
  assert.equal(maximumOccupancy([],instant(0),instant(1)),0);
  rejects(()=>maximumOccupancy([],instant(1),instant(0)),'INVALID_INTERVAL');
});
test('cancelled bookings and expired holds release capacity while completed turnaround buffers remain reserved',()=>{
  const items=[
    claim(0,60,1,{status:'cancelled'}),
    claim(0,75,1,{status:'completed'}), // includes 15-min turnaround buffer (#59)
    claim(0,60,1,{status:'pending',hold:false,expires_at:instant(90)}),
    claim(0,60,1,{status:'pending',hold:true,expires_at:instant(20)}),
    claim(0,60,1,{status:'pending',hold:true,expires_at:'invalid'}),
    claim(0,60,1,{status:'pending',hold:true,expires_at:instant(90)}),
    claim(0,60,2,{status:'in_progress'}),
  ];
  assert.equal(maximumOccupancy(items,instant(0),instant(60),instant(20)),4);
  // During the 60-75 turnaround window, completed booking still occupies 1 slot; at 75+ it is free.
  assert.equal(maximumOccupancy(items,instant(60),instant(75),instant(60)),1);
  assert.equal(maximumOccupancy(items,instant(75),instant(120),instant(75)),0);
});
test('direct payment dual confirmation covers all seven participant status combinations',()=>{
  assert.equal(directPaymentStatus(null,null),'awaiting_confirmations');
  assert.equal(directPaymentStatus(true,null),'consumer_reported_paid');
  assert.equal(directPaymentStatus(null,true),'provider_reported_received');
  assert.equal(directPaymentStatus(true,true),'confirmed_by_both');
  assert.equal(directPaymentStatus(false,false),'both_report_unpaid');
  assert.equal(directPaymentStatus(true,false),'disagreement');
  assert.equal(directPaymentStatus(false,true),'disagreement');
  assert.equal(directPaymentStatus(false,null),'one_reports_unpaid');
  assert.equal(directPaymentStatus(null,false),'one_reports_unpaid');
});
test('capacity sweep agrees with independent sampling across 200 schedules',()=>{
  let seed=41;const rand=()=>{seed=(seed*1664525+1013904223)>>>0;return seed;};
  for(let run=0;run<200;run++){
    const items=Array.from({length:20},()=>{const a=rand()%90;return claim(a,a+1+rand()%30,1+rand()%3);});let brute=0;
    for(let m=0;m<120;m++)brute=Math.max(brute,items.filter(c=>+new Date(c.starts_at)<=+new Date(instant(m))&&+new Date(c.ends_at)>+new Date(instant(m))).reduce((sum,c)=>sum+c.quantity,0));
    assert.equal(maximumOccupancy(items,instant(0),instant(120)),brute);
  }
});
const attempt={provider:'jazzcash',reference:'T1234',amount_minor:12345,environment:'sandbox',status:'pending'};
const evidence={...attempt,currency:'PKR',authenticated:true,status:'paid'};
test('payments bind authenticated provider, reference, amount, currency and environment',()=>{
  assert.equal(verifyPaymentEvidence(attempt,evidence),'paid');
  for(const [key,value] of [['provider','easypaisa'],['reference','T9999'],['amount_minor',12344],['currency','USD'],['environment','live']])rejects(()=>verifyPaymentEvidence(attempt,{...evidence,[key]:value}),'PAYMENT_MISMATCH');
  rejects(()=>verifyPaymentEvidence(attempt,{...evidence,authenticated:false}),'UNVERIFIED_GATEWAY');rejects(()=>verifyPaymentEvidence(attempt,{...evidence,status:'accepted'}),'INVALID_GATEWAY_STATUS');
});
test('late callbacks cannot regress verified paid or reversed states',()=>{
  assert.equal(verifyPaymentEvidence({...attempt,status:'paid'},{...evidence,status:'pending'}),'paid');
  assert.equal(verifyPaymentEvidence({...attempt,status:'paid'},{...evidence,status:'reversed'}),'reversed');
  assert.equal(verifyPaymentEvidence({...attempt,status:'reversed'},evidence),'reversed');
});
test('moderation rejects contact-sharing corpus but permits ordinary booking and scheduling messages',()=>{
  for(const value of ['03 00 123 4567','+92 (300) 1234567','ali@example.com','ali at example dot com','https://example.invalid/pay','@some_handle','wa.me/923001234567','message me on WhatsApp','zero three zero zero one two three four five six seven','０３００１２３４５６７','٠٣٠٠١٢٣٤٥٦٧','۰۳۰۰۱۲۳۴۵۶۷','ａｌｉ＠ｅｘａｍｐｌｅ．ｃｏｍ','a\u200bli@example.com'])assert(moderationReason(value),value);
  for(const value of ['Is the gate open?','My booking starts at 8:30.','I have one car.','The Type 2 connector is suitable.','Parking bay 42 is occupied.','Can I arrive five minutes early?','Arriving on 12/05/2026 at 14:30 for 2 hours.','Booked for 2026-12-05 from 09:30 to 11:30 at bay 2.'])assert.equal(moderationReason(value),null,value);
  rejects(()=>moderationReason(' '),'INVALID_TEXT');
});
test('evidence content, declared type and maximum size are checked',()=>{
  for(const [type,bytes] of [['image/jpeg',[255,216,255,0]],['image/png',[137,80,78,71,13,10,26,10]],['application/pdf',[37,80,68,70,45]]])assert.equal(fileType(Uint8Array.from(bytes),type),type);
  rejects(()=>fileType(Uint8Array.of(0,1,2),'image/jpeg'),'UNSAFE_FILE');rejects(()=>fileType(Uint8Array.of(255,216,255),'application/pdf'),'UNSAFE_FILE');rejects(()=>fileType(new Uint8Array(0),'image/png'),'INVALID_FILE_SIZE');rejects(()=>fileType(new Uint8Array(10*1024*1024+1),'image/png'),'INVALID_FILE_SIZE');rejects(()=>fileType(Uint8Array.of(1),'text/html'),'UNSAFE_FILE');
});
test('gateway endpoints reject misleading hosts, credentials, ports and insecure schemes',()=>{
  const hosts=['sandbox.jazzcash.com.pk'];assert.equal(safeGatewayUrl('https://sandbox.jazzcash.com.pk/Pay',hosts),'https://sandbox.jazzcash.com.pk/Pay');
  for(const url of ['http://sandbox.jazzcash.com.pk/pay','https://sandbox.jazzcash.com.pk.evil.invalid/pay','https://user:pass@sandbox.jazzcash.com.pk/pay','https://127.0.0.1/pay','https://sandbox.jazzcash.com.pk:444/pay'])rejects(()=>safeGatewayUrl(url,hosts),'INVALID_GATEWAY_URL');
});
test('JazzCash signing agrees with an independent crypto implementation',async()=>{
  const fields={pp_TxnRefNo:'T1',pp_Amount:'100',pp_Password:'test-value',pp_Empty:'',pp_Null:null,pp_SecureHash:'not-signed',unrelated:'not-signed'};
  const canonical=canonicalJazzCash(fields,'salt');assert.equal(canonical,'salt&100&test-value&T1');
  assert.equal(await hmacHex(canonical,'salt'),createHmac('sha256','salt').update(canonical).digest('hex').toUpperCase());
  assert(constantTimeEqual('ABC','ABC'));assert(!constantTimeEqual('ABC','AB'));assert(!constantTimeEqual('ABC','ABD'));assert(!constantTimeEqual(null,'ABC'));
});
test('money conversions preserve paisa and reject ambiguous decimal inputs',()=>{
  for(const amount of [0,1,99,100,12345,999999999999])assert.equal(decimalToMinor(minorToDecimal(amount)),amount);
  assert.equal(decimalToMinor('12.3'),1230);for(const value of ['1.234','-1','1e2','1,000','abc',''])rejects(()=>decimalToMinor(value),'INVALID_AMOUNT');assert.equal(htmlEscape('<script>"x"&\''),'&lt;script&gt;&quot;x&quot;&amp;&#39;');
});
