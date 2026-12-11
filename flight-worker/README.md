# OurSky flight worker

A small Cloudflare Worker behind the Visit card's live flight tracking (premium).
It looks flights up on FlightAware AeroAPI and pushes travel-day changes to the
flight Live Activity through Apple's push service (APNs).

## One-time setup

1. **FlightAware key:** sign in at flightaware.com, open AeroAPI, choose the
   *Personal* tier (free $5 of lookups a month, for development only; the App Store
   app needs the *Standard* tier), and create an API key.
2. **Apple push key:** in developer.apple.com, go to Certificates, Identifiers &
   Profiles › Keys › **+**, tick *Apple Push Notifications service (APNs)*, and
   download the `.p8` file. Note its **Key ID**. You can only download it once, so
   keep it somewhere safe.
3. **Deploy:** from this folder:
   ```sh
   npm install -g wrangler        # once
   npx wrangler login
   npx wrangler kv namespace create FLIGHTS        # paste the id into wrangler.toml
   # paste the Key ID from step 2 into APNS_KEY_ID in wrangler.toml
   npx wrangler secret put AEROAPI_KEY            # paste the FlightAware key
   npx wrangler secret put APNS_KEY               # paste the whole .p8 file contents
   npx wrangler secret put APP_TOKEN              # paste a long random string
   npx wrangler deploy
   ```
   `deploy` prints the worker URL, e.g. `https://oursky-flights.<you>.workers.dev`.
4. **App:** put that URL and the same `APP_TOKEN` in `LDWeather/FlightTracking.swift`
   (`FlightConfig`).

## Cost

Each lookup is one AeroAPI query ($0.005 on Personal and Standard). Lookups are
cached for 10 minutes. On travel day a tracked flight is checked every 30 minutes,
then every 5 minutes from 3 hours before departure and in the last hour before
landing, and every 15 minutes in the air. The app offers live tracking from 12 hours
before departure, so a tracked flight costs roughly 60 to 100 queries (about $0.30
to $0.50). Several phones following the same flight share each check.

## Endpoints

All need the header `X-OurSky-Token: <APP_TOKEN>`.

- `GET /v1/flight?ident=AC856&date=2026-12-12`: the flight landing on that day
  (or departing, if none lands then). `{state:"too_early"}` more than ~2 days out,
  which is AeroAPI's limit.
- `POST /v1/track {faFlightId, pushToken, sandbox}`: start Live Activity updates.
- `DELETE /v1/track {pushToken}`: stop.

## Switching provider

Flight data is behind `providers` in `src/index.js`. To add AeroDataBox, add an
entry with the same `byIdent` / `byId` functions returning the same normalized
shape, then set `FLIGHT_PROVIDER` in `wrangler.toml`.
