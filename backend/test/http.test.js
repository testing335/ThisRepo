import test from 'node:test';
import assert from 'node:assert/strict';
import {parseResponse} from '../functions/_shared/http.ts';
import {AppError} from '../functions/_shared/domain.js';

test('raw Auth numeric status retains its string error code and denial status',async()=>{
  const response=new Response(JSON.stringify({code:403,error_code:'bad_jwt',msg:'Invalid JWT'}),{status:403});
  await assert.rejects(parseResponse(response),error=>error instanceof AppError && error.code==='bad_jwt' && error.status===403 && error.message==='Invalid JWT');
});
test('PostgREST string error codes and messages remain intact',async()=>{
  const response=new Response(JSON.stringify({code:'42501',message:'SESSION_REVOKED'}),{status:403});
  await assert.rejects(parseResponse(response),error=>error instanceof AppError && error.code==='42501' && error.status===403 && error.message==='SESSION_REVOKED');
});
test('unrecognised numeric service errors have a usable string contract',async()=>{
  const response=new Response(JSON.stringify({code:502,message:7}),{status:502});
  await assert.rejects(parseResponse(response),error=>error instanceof AppError && error.code==='SERVICE_ERROR' && error.status===502 && typeof error.message==='string');
});
