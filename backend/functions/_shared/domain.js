// Dependency-free rules used by the deployed Edge Functions and their tests.
export class AppError extends Error {
  constructor(code, message, status = 400) { super(message); this.code = code; this.status = status; }
}
export function requireValue(value, code, message, status = 400) {
  if (!value) throw new AppError(code, message, status);
}
export function integer(value, min = 0, max = Number.MAX_SAFE_INTEGER) {
  requireValue(Number.isSafeInteger(value) && value >= min && value <= max,
    'INVALID_INTEGER', 'A whole number in the permitted range is required.'); return value;
}
export function text(value, min = 1, max = 1000) {
  requireValue(typeof value === 'string' && value.trim().length >= min && value.trim().length <= max,
    'INVALID_TEXT', `Text must contain between ${min} and ${max} characters.`);
  return value.trim();
}
export function uuid(value) {
  requireValue(typeof value === 'string' && /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(value),
    'INVALID_ID', 'The record identifier is invalid.'); return value;
}
export function priceForInterval(rateMinor, unitMinutes, start, end) {
  integer(rateMinor, 1, 100000000); integer(unitMinutes, 1, 1440);
  const duration = new Date(end).getTime() - new Date(start).getTime();
  requireValue(Number.isFinite(duration) && duration > 0 && duration <= 7 * 86400000,
    'INVALID_INTERVAL', 'Choose an interval longer than zero and no longer than seven days.');
  return integer(Math.ceil(duration / (unitMinutes * 60000)) * rateMinor, 1);
}
export function feeBreakdown(grossMinor, basisPoints) {
  integer(grossMinor, 0, 10000000000); integer(basisPoints, 0, 10000);
  const fee = Number((BigInt(grossMinor) * BigInt(basisPoints) + 5000n) / 10000n);
  return { gross_minor: grossMinor, fee_minor: fee, net_minor: grossMinor - fee, currency: 'PKR' };
}
export function maximumOccupancy(claims, start, end, now = new Date()) {
  const a = +new Date(start), b = +new Date(end), clock = +new Date(now);
  requireValue(Number.isFinite(a) && Number.isFinite(b) && a < b, 'INVALID_INTERVAL', 'Invalid interval.');
  const events = new Map();
  for (const c of claims) {
    // Completed bookings retain their turnaround claim window until c.ends_at (#59).
    if (!['pending','confirmed','checked_in','in_progress','completion_pending','completed'].includes(c.status)) continue;
    if (c.status === 'pending' && (!c.hold || !Number.isFinite(+new Date(c.expires_at)) || +new Date(c.expires_at) <= clock)) continue;
    const s = Math.max(a, +new Date(c.starts_at)), e = Math.min(b, +new Date(c.ends_at));
    if (!(s < e)) continue;
    const q = integer(c.quantity ?? 1, 1, 100);
    events.set(s, (events.get(s) ?? 0) + q); events.set(e, (events.get(e) ?? 0) - q);
  }
  let active = 0, peak = 0;
  for (const [, delta] of [...events].sort((x,y) => x[0]-y[0])) { active += delta; peak = Math.max(peak, active); }
  return peak;
}
export function directPaymentStatus(consumerPaid, providerReceived) {
  if (consumerPaid === true && providerReceived === true) return 'confirmed_by_both';
  if (consumerPaid === false && providerReceived === false) return 'both_report_unpaid';
  if ((consumerPaid === true && providerReceived === false) || (consumerPaid === false && providerReceived === true)) return 'disagreement';
  if (consumerPaid === true && providerReceived == null) return 'consumer_reported_paid';
  if (consumerPaid == null && providerReceived === true) return 'provider_reported_received';
  if ((consumerPaid === false && providerReceived == null) || (consumerPaid == null && providerReceived === false)) return 'one_reports_unpaid';
  return 'awaiting_confirmations';
}
export function verifyPaymentEvidence(attempt, evidence) {
  requireValue(evidence.authenticated === true, 'UNVERIFIED_GATEWAY', 'Payment evidence is not authenticated.', 403);
  requireValue(evidence.reference === attempt.reference && evidence.provider === attempt.provider &&
    evidence.currency === 'PKR' && evidence.amount_minor === attempt.amount_minor &&
    evidence.environment === attempt.environment, 'PAYMENT_MISMATCH', 'The gateway evidence does not match this payment.', 409);
  requireValue(['paid','failed','pending','unknown','reversed'].includes(evidence.status),
    'INVALID_GATEWAY_STATUS', 'Unrecognised gateway result.');
  if (attempt.status === 'paid' && evidence.status !== 'reversed') return 'paid';
  if (attempt.status === 'reversed') return 'reversed';
  return evidence.status;
}
export function moderationReason(message) {
  const value = text(message, 1, 4000).normalize('NFKC').toLowerCase()
    .replace(/[٠-٩]/g, m => String(m.charCodeAt(0)-0x0660))
    .replace(/[۰-۹]/g, m => String(m.charCodeAt(0)-0x06f0))
    .replace(/[\u200b-\u200f\u202a-\u202e\u2060-\u206f]/g, '')
    .replace(/\b(at|dot)\b/g, m => m === 'at' ? '@' : '.')
    .replace(/\b(zero|one|two|three|four|five|six|seven|eight|nine)\b/g,
      m => String(['zero','one','two','three','four','five','six','seven','eight','nine'].indexOf(m)));
  // Strip ordinary calendar dates and clock times before scanning for phone numbers (#39).
  const stripped = value
    .replace(/\b\d{4}[-/.]\d{1,2}[-/.]\d{1,2}\b/g, ' ')
    .replace(/\b\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4}\b/g, ' ')
    .replace(/\b\d{1,2}:\d{2}(?::\d{2})?\b/g, ' ');
  if (/[a-z0-9._%+-]+\s*@\s*[a-z0-9.-]+\s*\.\s*[a-z]{2,}/i.test(value)) return 'email';
  if (/(?:^|[^0-9a-z])(?:\+?92|0)[\s().-]*3(?:[\s().-]*\d){9}(?:[^0-9]|$)/.test(stripped) || /(?:^|[^0-9a-z])\+?(\d[\s().-]*){8,}(?:[^0-9]|$)/.test(stripped)) return 'phone';
  if (/(?:https?:\/\/|www\.|wa\.me\/|t\.me\/|instagram\.com\/|facebook\.com\/|@\w{3,})/.test(value)) return 'contact_link';
  if (/\b(?:whatsapp|telegram|instagram|snapchat|facebook|call me|contact me)\b/.test(value)) return 'off_platform';
  return null;
}
export function fileType(bytes, declaredType) {
  requireValue(bytes instanceof Uint8Array && bytes.length > 0 && bytes.length <= 10 * 1024 * 1024,
    'INVALID_FILE_SIZE', 'Choose a non-empty file up to 10 MB.');
  const signatures = {
    'image/jpeg': b => b[0] === 255 && b[1] === 216 && b[2] === 255,
    'image/png': b => [137,80,78,71,13,10,26,10].every((v,i) => b[i] === v),
    'application/pdf': b => String.fromCharCode(...b.subarray(0,5)) === '%PDF-',
  };
  requireValue(Boolean(signatures[declaredType]?.(bytes)), 'UNSAFE_FILE', 'The file content does not match a permitted JPG, PNG or PDF.');
  return declaredType;
}
export function safeGatewayUrl(value, hosts) {
  const url = new URL(value);
  requireValue(url.protocol === 'https:' && hosts.includes(url.hostname) && (!url.port || url.port==='443') && !url.username && !url.password,
    'INVALID_GATEWAY_URL', 'The payment endpoint is not an approved HTTPS gateway.', 503);
  return url.toString();
}
export function canonicalJazzCash(fields, salt) {
  return `${salt}&${Object.keys(fields).filter(k => k.startsWith('pp_') && k !== 'pp_SecureHash' && fields[k] !== '' && fields[k] != null)
    .sort().map(k => String(fields[k])).join('&')}`;
}
export async function hmacHex(message, secret) {
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret), { name:'HMAC',hash:'SHA-256' },false,['sign']);
  const signature = await crypto.subtle.sign('HMAC',key,new TextEncoder().encode(message));
  return [...new Uint8Array(signature)].map(b => b.toString(16).padStart(2,'0')).join('').toUpperCase();
}
export function constantTimeEqual(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  let difference = a.length ^ b.length;
  for (let i=0;i<Math.max(a.length,b.length);i++) difference |= (a.charCodeAt(i)||0) ^ (b.charCodeAt(i)||0);
  return difference === 0;
}
export function htmlEscape(value) { return String(value).replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])); }
export function minorToDecimal(amount) { integer(amount,0); return `${Math.floor(amount/100)}.${String(amount%100).padStart(2,'0')}`; }
export function decimalToMinor(value) {
  requireValue(typeof value === 'string' && /^\d{1,10}(?:\.\d{1,2})?$/.test(value),'INVALID_AMOUNT','Invalid decimal amount.');
  const [whole, fractional=''] = value.split('.'); return integer(Number(whole)*100+Number(fractional.padEnd(2,'0')));
}
