import base64
import importlib.util
import json
import pathlib
import unittest

spec = importlib.util.spec_from_file_location('pnc_config', pathlib.Path(__file__).with_name('validate-config.py'))
config = importlib.util.module_from_spec(spec)
spec.loader.exec_module(config)


class PublicConfigurationTest(unittest.TestCase):
    def values(self):
        return {'SUPABASE_URL': 'https://project.invalid', 'SUPABASE_PUBLISHABLE_KEY': 'sb_publishable_fixture'}

    def test_debug_allows_optional_google_maps_key_for_fallback_testing(self):
        config.validate(self.values(), 'debug')
        config.validate({**self.values(), 'GOOGLE_MAPS_ANDROID_KEY': 'AIzaSyFixturePublicClientKey'}, 'debug')

    def test_private_keys_and_unrecognised_fields_are_rejected(self):
        for extra in [{'SUPABASE_PUBLISHABLE_KEY': 'sb_secret_fixture'}, {'GOOGLE_ROUTES_SERVER_KEY': 'private'}]:
            with self.assertRaises(ValueError):
                config.validate({**self.values(), **extra}, 'debug')

    def test_privileged_or_malformed_jwt_is_rejected(self):
        for claims in [{'role': 'service_role'}, [], {'role': 'authenticated'}]:
            encoded = base64.urlsafe_b64encode(json.dumps(claims).encode()).decode().rstrip('=')
            with self.assertRaises(ValueError):
                config.validate({**self.values(), 'SUPABASE_PUBLISHABLE_KEY': f'header.{encoded}.signature'}, 'debug')

    def test_map_and_routing_endpoints_require_https_without_embedded_credentials(self):
        for field, url in [
            ('MAP_TILE_URL_TEMPLATE', 'http://tiles.invalid/{z}/{x}/{y}.png'),
            ('MAP_TILE_URL_TEMPLATE', 'https://user:pass@tiles.invalid/{z}/{x}/{y}.png'),
            ('MAP_TILE_URL_TEMPLATE', 'https://tiles.invalid/map.png'),
            ('ROUTING_BASE_URL', 'https://routes.invalid/route?secret=value'),
            ('ROUTING_BASE_URL', 'https://user:pass@routes.invalid/route'),
        ]:
            with self.assertRaises(ValueError):
                config.validate({**self.values(), field: url}, 'debug')

    def test_production_requires_google_maps_key_and_approved_routing_endpoint(self):
        base_release = {**self.values(), **{key: 'fixture' for key in [
            'FIREBASE_API_KEY', 'FIREBASE_APP_ID', 'FIREBASE_SENDER_ID', 'FIREBASE_PROJECT_ID',
        ]}}
        # Missing GOOGLE_MAPS_ANDROID_KEY fails release validation
        with self.assertRaises(ValueError):
            config.validate({**base_release, 'ROUTING_BASE_URL': 'https://routing.owner.invalid/route/v1/driving'}, 'release')
        # Community routing fails release validation even with Google Maps key
        with self.assertRaises(ValueError):
            config.validate({**base_release, 'GOOGLE_MAPS_ANDROID_KEY': 'AIzaSyFixtureKey'}, 'release')
        # Both present succeeds
        config.validate({
            **base_release,
            'GOOGLE_MAPS_ANDROID_KEY': 'AIzaSyFixtureKey',
            'ROUTING_BASE_URL': 'https://routing.owner.invalid/route/v1/driving',
        }, 'release')


if __name__ == '__main__':
    unittest.main()
