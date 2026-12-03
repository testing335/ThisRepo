#!/usr/bin/env python3
"""Exercise real RPCs concurrently, only in a disposable local Supabase database."""
import concurrent.futures
import json
import os
import subprocess
import uuid
from urllib.parse import urlparse

database_url=os.environ.get('PNC_TEST_DATABASE_URL','')
parsed=urlparse(database_url)
if parsed.hostname not in ('127.0.0.1','localhost','::1') or parsed.scheme not in ('postgres','postgresql'):
    raise SystemExit('Set PNC_TEST_DATABASE_URL to the isolated local test database. Hosted databases are refused.')

def sql(source):
    result=subprocess.run(['psql',database_url,'-X','-q','-A','-t','-v','ON_ERROR_STOP=1'],input=source,text=True,capture_output=True,timeout=90)
    if result.returncode:
        raise RuntimeError(result.stderr.strip())
    return result.stdout.strip()

def identifier(name):
    return str(uuid.uuid5(uuid.NAMESPACE_URL,'park-n-charge-local-concurrency/'+name))

provider=identifier('provider');provider_session=identifier('provider-session')
consumers=[identifier('consumer-'+str(i)) for i in range(30)]
sessions=[identifier('session-'+str(i)) for i in range(30)]
vehicles=[identifier('vehicle-'+str(i)) for i in range(30)]

def call(user,session,action,data,request=None):
    claims=json.dumps({'sub':user,'role':'authenticated','session_id':session,'aal':'aal1'})
    payload=json.dumps(data).replace("'","''")
    command=request or str(uuid.uuid4())
    source=f"begin; do $test$ begin perform set_config('request.jwt.claims','{claims}',true); end $test$; set local role authenticated; select public.pnc_mutate('{action}','{payload}'::jsonb,'{command}'::uuid); commit;"
    return json.loads(sql(source))

accounts=[provider]+consumers
setup=[]
for i,user in enumerate(accounts):
    setup.append(f"insert into auth.users(id,aud,role,email,email_confirmed_at,raw_user_meta_data) values('{user}','authenticated','authenticated','concurrency-{i}@pnc-test.invalid',now(),'{{\"display_name\":\"Concurrency fixture\",\"terms_accepted\":true,\"terms_version\":\"2026-12-02\",\"privacy_version\":\"2026-12-02\"}}');")
for user,session in [(provider,provider_session)]+list(zip(consumers,sessions)):
    setup.append(f"insert into auth.sessions(id,user_id,created_at,updated_at) values('{session}','{user}',now(),now());")
for user,vehicle in zip(consumers,vehicles):
    setup.append(f"insert into private.vehicles(id,user_id,label,category,electric,connector) values('{vehicle}','{user}','EV fixture','car',true,'Type 2');")
setup.append(f"insert into private.provider_applications(user_id,legal_name,identity_number,permission_description,status) values('{provider}','Concurrency provider','TEST-CONCURRENCY','Disposable isolated database fixture.','approved');")
setup.append(f"insert into private.policy_versions(approved,effective_at,fee_basis_points,cancellation_fine_minor,holds_enabled,approved_by,reason) values(true,now(),500,20000,false,'{provider}','Local concurrency test without pending holds.');")
sql('begin;'+''.join(setup)+'commit;')
opening=json.dumps([{'weekday':i,'start_minute':0,'end_minute':1440} for i in range(7)])

for scenario,capacities,kind in [('single',[1],'parking'),('multiple',[3],'parking'),('combined',[3,2],'combined')]:
    listing=identifier(scenario+'-listing');revision=identifier(scenario+'-revision')
    resources=[identifier(scenario+'-resource-'+str(i)) for i in range(len(capacities))]
    source=[]
    for i,(resource,capacity) in enumerate(zip(resources,capacities)):
        resource_kind='charging' if kind=='combined' and i==1 else 'parking'
        connector="'Type 2'" if resource_kind=='charging' else 'null'
        source.append(f"insert into private.resources(id,owner_id,label,kind,capacity,connector,power_kw,opening) values('{resource}','{provider}','{scenario} resource {i}','{resource_kind}',{capacity},{connector},{7 if resource_kind=='charging' else 'null'},'{opening}'::jsonb);")
    source.append(f"insert into private.listings(id,owner_id,active) values('{listing}','{provider}',true);")
    source.append(f"insert into private.listing_revisions(id,listing_id,version,title,description,service_type,address,location,vehicle_types,rate_minor,unit_minutes,status) values('{revision}','{listing}',1,'{scenario} fixture','Concurrency test listing only.','{kind}','Test address in Lahore',extensions.st_setsrid(extensions.st_makepoint(74.3587,31.5204),4326)::extensions.geography,array['car'],10000,60,'approved');")
    source.append(f"update private.listings set approved_revision_id='{revision}' where id='{listing}';")
    for resource in resources:
        source.append(f"insert into private.listing_resources(revision_id,resource_id) values('{revision}','{resource}');")
    sql('begin;'+''.join(source)+'commit;')
    interval=json.loads(sql("select jsonb_build_object('starts_at',now()+interval '2 days','ends_at',now()+interval '2 days 1 hour');"))

    def request(i):
        quote=call(consumers[i],sessions[i],'quote',{'listing_id':listing,'vehicle_id':vehicles[i],**interval})
        return call(consumers[i],sessions[i],'request_booking',{'quote_id':quote['id']})['id']
    with concurrent.futures.ThreadPoolExecutor(max_workers=30) as pool:
        bookings=list(pool.map(request,range(30)))
    request_ids={booking:str(uuid.uuid4()) for booking in bookings}

    def approve(booking):
        try:
            return call(provider,provider_session,'approve_booking',{'id':booking},request_ids[booking])
        except RuntimeError as error:
            if 'SLOT_UNAVAILABLE' not in str(error):
                raise
            return None
    with concurrent.futures.ThreadPoolExecutor(max_workers=30) as pool:
        results=list(pool.map(approve,bookings))
    winners=[booking for booking,result in zip(bookings,results) if result is not None]
    expected=min(capacities)
    if len(winners)!=expected:
        raise AssertionError(f'{scenario}: expected {expected} confirmations; got {len(winners)}')
    for resource in resources:
        count=int(sql(f"select count(*) from private.claims c join private.bookings b on b.id=c.booking_id where c.resource_id='{resource}' and b.status='confirmed';"))
        if count!=expected:
            raise AssertionError(f'{scenario}: partial or excessive claim count {count}')
    winner=winners[0]
    before=int(sql(f"select count(*) from private.booking_events where booking_id='{winner}';"))
    with concurrent.futures.ThreadPoolExecutor(max_workers=10) as pool:
        replayed=list(pool.map(lambda _:call(provider,provider_session,'approve_booking',{'id':winner},request_ids[winner]),range(10)))
    if any(record['id']!=winner for record in replayed):
        raise AssertionError('An idempotent replay changed the booking identity.')
    after=int(sql(f"select count(*) from private.booking_events where booking_id='{winner}';"))
    if before!=after:
        raise AssertionError('Idempotent approval replay duplicated history.')
    print(json.dumps({'scenario':scenario,'connections':30,'requests':len(bookings),'confirmed':len(winners),
      'expected_capacity':expected,'combined_claims_atomic':True,'approval_replays':10,'duplicate_events':after-before}))

print('Real concurrent booking RPC assertions passed in the isolated local database.')
