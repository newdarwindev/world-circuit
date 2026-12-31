# Offline HTTP film fixture · interface v1

This module supplies one fixed, fictional synthetic silent video to Godot as loopback MJPEG. It is not a general proxy or URL loader. The runtime source is the preencoded `fixtures/game-loop.mjpg`: 60 original synthetic 640×360 JPEG frames, paced at 30 fps and looped by the Node server. It is about 1.2 MB, well below the 4 MiB fixture bound, contains no audio, and needs no FFmpeg on the receiving machine. The bundled MP4 is retained as an optional authoring source; it is not read at runtime. The server binds to `127.0.0.1` and serves only `/v1/film.mjpg` plus local `/v1/status`.

No server starts during ordinary game launch. The game or a user-selected studio control must instantiate `res://floor/http_film.gd` and call `start()`. It chooses an OS ephemeral port, launches the repository's Node-only fixture server, validates its versioned ready record, and requests the fixed local route. `pixels` is an `ImageTexture` updated in place with the latest decoded JPEG, so an existing 3D monitor can use it as a `Texture2D`.

```gdscript
var film := preload("res://floor/http_film.gd").new()
add_child(film)
film.frame_ready.connect(func(texture: Texture2D, _meta: Dictionary): monitor_material.albedo_texture = texture)
film.start() # Call only from an explicit control or workflow selection.
# film.suspend_stream() / film.resume_stream() temporarily interrupt and reconnect.
# film.stop() shuts down the endpoint and its FFmpeg child.
```

## Wire format

`GET /v1/film.mjpg` responds with `multipart/x-mixed-replace; boundary=wc-mjpeg-v1` and an `X-WC-Film-Version: 1` response header. Each part has `Content-Type: image/jpeg`, a bounded `Content-Length`, `X-Frame-Sequence`, and `X-Source-Time-Ms`, followed by one JPEG. The receiver rejects a wrong response type, malformed part header, invalid CRLF terminator, unsupported dimensions, or JPEG over 2 MiB.

The server caps each client's queued socket bytes at 96 KiB. Each JPEG is limited to 90 KiB so a complete multipart frame fits inside the cap. While a subscriber is behind that bound, it skips newly paced frames instead of accumulating a stale queue; status reports queue high-water and drop counts. The receiver also retains only the newest undecoded JPEG. It tracks multipart loss, decoded/upload timing, source sequence, received bytes, and reconnect count. FFmpeg restarts after an unexpected exit; Godot reconnects with a bounded 100 ms to 2 s backoff if the feed stalls or its socket fails. `suspend_stream()` and `resume_stream()` provide an explicit interruption/recovery control. `failed` reports terminal faults; `reconnecting` reports transient interruption and retry delay.

## QA

Run the local server framing, fixed-route, health, and slow-client freshness checks:

```sh
node native/bench/stream/test_server.cjs
```

Run the headless Godot integration check with a dummy audio device:

```sh
Godot --headless --audio-driver Dummy --path native/project \
  -s res://qa/http_film.gd -- \
  --out /absolute/path/to/http-film-qa.json
```

The Godot QA receives frames, checks the 640×360 texture and v1 metadata, suspends/resumes the reader, verifies new frames and recovery accounting, stops the server, and starts a fresh instance. It does not open a window or play audio. Use the project-provided Godot binary when running this command.

## Regenerating the bundled MJPEG

On an authoring machine with FFmpeg, regenerate the 2-second silent clip from its built-in `testsrc2` pattern and fixed mint/coral monitor markers; runtime playback remains Node-only:

```sh
ffmpeg -hide_banner -loglevel error -y \
  -f lavfi -i "testsrc2=size=640x360:rate=30:duration=2,drawgrid=width=64:height=64:thickness=1:color=white@0.16,drawbox=x=80:y=150:w=38:h=38:color=0x35e6a4:t=fill,drawbox=x=522:y=172:w=38:h=38:color=0xff5577:t=fill" \
  -an -frames:v 60 -c:v mjpeg -q:v 7 -f image2pipe \
  native/bench/stream/fixtures/game-loop.mjpg
```

The server validates every frame as a 640×360 JPEG, limits the bundle to 4 MiB and 120 frames, then reads it once into bounded memory.
