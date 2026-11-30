#!/usr/bin/env python3
import json
import sys
from urllib.parse import urlparse

PUBLIC_FIELDS = {
    'SUPABASE_URL', 'SUPABASE_PUBLISHABLE_KEY', 'GOOGLE_MAPS_ANDROID_KEY',
    'GOOGLE_MAPS_WEB_KEY', 'FIREBASE_API_KEY', 'FIREBASE_APP_ID',
    'FIREBASE_SENDER_ID', 'FIREBASE_PROJECT_ID', 'MAP_TILE_URL_TEMPLATE',
    'MAP_TILE_ATTRIBUTION', 'ROUTING_BASE_URL',
}
DEFAULT_ROUTING = 'https://routing.openstreetmap.de/routed-car/route/v1/driving'


def https_url(value, field):
    if not isinstance(value, str):
        raise ValueError(f'{field} must be an HTTPS URL.')
    url = urlparse(value)
    if url.scheme != 'https' or not url.hostname or url.username or url.password or url.fragment:
        raise ValueError(f'{field} must be an HTTPS URL without embedded credentials or a fragment.')
    return url


def validate(values, mode):
    if mode not in ('debug', 'release') or not isinstance(values, dict):
        raise ValueError('Use a JSON object and debug or release mode.')
    if set(values) - PUBLIC_FIELDS:
        raise ValueError('Unexpected configuration field; server secrets must not enter an Android build.')
    required = ['SUPABASE_URL', 'SUPABASE_PUBLISHABLE_KEY']
    if mode == 'release':
        required += [
            'GOOGLE_MAPS_ANDROID_KEY',
            'FIREBASE_API_KEY', 'FIREBASE_APP_ID', 'FIREBASE_SENDER_ID', 'FIREBASE_PROJECT_ID',
        ]
    missing = [key for key in required if not isinstance(values.get(key), str) or not values[key].strip()]
    if missing:
        raise ValueError('Missing configuration: ' + ', '.join(missing))
    https_url(values['SUPABASE_URL'], 'SUPABASE_URL')
    key = values['SUPABASE_PUBLISHABLE_KEY']
    if key.startswith('sb_secret_'):
        raise ValueError('A secret API key must never enter a client build.')
    if key.count('.') == 2:
        import base64
        try:
            claims = json.loads(base64.urlsafe_b64decode(key.split('.')[1] + '==='))
        except (ValueError, UnicodeDecodeError):
            raise ValueError('Invalid client key format.') from None
        if not isinstance(claims, dict) or claims.get('role') != 'anon':
            raise ValueError('Only a public anon or publishable key is allowed in an Android build.')
    if 'MAP_TILE_URL_TEMPLATE' in values:
        tiles = values['MAP_TILE_URL_TEMPLATE']
        https_url(tiles, 'MAP_TILE_URL_TEMPLATE')
        if not all(token in tiles for token in ('{z}', '{x}', '{y}')):
            raise ValueError('The tile template must contain {z}, {x} and {y}.')
    if 'MAP_TILE_ATTRIBUTION' in values:
        attribution = values['MAP_TILE_ATTRIBUTION']
        if not isinstance(attribution, str) or not attribution.strip():
            raise ValueError('Visible map attribution is required.')
    routing = https_url(values.get('ROUTING_BASE_URL', DEFAULT_ROUTING), 'ROUTING_BASE_URL')
    if routing.query:
        raise ValueError('ROUTING_BASE_URL must not contain a query.')
    if mode == 'release' and routing.hostname in ('routing.openstreetmap.de', 'router.project-osrm.org'):
        raise ValueError('Configure an owned or approved OSRM routing endpoint before production release; the community endpoint is for the FYP staging build.')


if __name__ == '__main__':
    try:
        path, mode = sys.argv[1:]
        with open(path, encoding='utf-8') as source:
            validate(json.load(source), mode)
    except (ValueError, OSError) as error:
        raise SystemExit(str(error)) from None
    print('Public client configuration validated; no values printed.')
