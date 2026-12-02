#!/usr/bin/env python3
import os
from pathlib import Path
import re
root=Path(__file__).resolve().parent.parent
path=root/'supabase/config.toml'
text=path.read_text()
start=text.index('[auth]\n');end=text.find('\n[',start+1)
if end<0:end=len(text)
section=text[start:end]
web_urls=['https://admin.parkncharge.pk/**','http://localhost:3000/**','http://localhost:8080/**']
extra_web=os.environ.get('PNC_ADMIN_WEB_URL','').strip()
if extra_web:
 web_urls.insert(0,extra_web.rstrip('/')+'/**')
redirects=['pk.parkncharge.app://login-callback/']+web_urls
redirects_toml='['+', '.join(f'"{u}"' for u in redirects)+']'
section=re.sub(r'^site_url\s*=.*$', 'site_url = "pk.parkncharge.app://login-callback/"',section,flags=re.M)
section=re.sub(r'^additional_redirect_urls\s*=.*$', f'additional_redirect_urls = {redirects_toml}',section,flags=re.M)
section=re.sub(r'^minimum_password_length\s*=.*$', 'minimum_password_length = 12',section,flags=re.M)
text=text[:start]+section+text[end:]
# Edge handlers verify user JWTs through Auth + database checks themselves.
# The payment callback and scheduler cannot require a user JWT at the proxy.
for function in ['payments','files','routes','account','notifications','settlements']:
 header='[functions.'+function+']'
 if header not in text:text+='\n'+header+'\nverify_jwt = false\n'
path.write_text(text)
