# Supabase setup

1. In the Supabase SQL Editor, run [`schema.sql`](schema.sql).
2. The browser app uses the project's public publishable key and connects to the configured project URL in `index.html`.
3. Open the map from two browsers, enter the same room code, and press **Co-op**. Room progress is stored in `public.coop_room_state`; Realtime broadcasts send live updates.

Room codes are not authentication. The SQL policy allows anonymous access to room state, so only use this setup for non-sensitive game progress and do not treat a room code as a secret.
