import { actor, body, env, json, parseResponse, read, remote, serve } from '../_shared/http.ts';
import { requireValue, uuid } from '../_shared/domain.js';
serve(async (req, correlation)=>{
  const {token}=await actor(req); const data=await body(req);
  const destination=await read(token,'directions_context',{id:uuid(data.booking_id)});
  const latitude=Number(data.latitude),longitude=Number(data.longitude);
  requireValue(Number.isFinite(latitude)&&latitude>=-90&&latitude<=90&&Number.isFinite(longitude)&&longitude>=-180&&longitude<=180,'INVALID_LOCATION','Choose a valid origin.');
  const result=await parseResponse(await remote('https://routes.googleapis.com/directions/v2:computeRoutes',{
    method:'POST',headers:{'Content-Type':'application/json','X-Goog-Api-Key':env('GOOGLE_ROUTES_SERVER_KEY'),
      'X-Goog-FieldMask':'routes.duration,routes.distanceMeters,routes.polyline.encodedPolyline,routes.legs.steps.navigationInstruction,routes.legs.steps.distanceMeters'},
    body:JSON.stringify({origin:{location:{latLng:{latitude,longitude}}},destination:{location:{latLng:{latitude:destination.latitude,longitude:destination.longitude}}},travelMode:'DRIVE',routingPreference:'TRAFFIC_AWARE',computeAlternativeRoutes:false,languageCode:'en',units:'METRIC'}),
  }));
  requireValue(result.routes?.length>0,'ROUTE_UNAVAILABLE','No route is currently available. Your booking and address are still accessible.',503);
  return json({...destination,route:result.routes[0],correlation_id:correlation});
});
