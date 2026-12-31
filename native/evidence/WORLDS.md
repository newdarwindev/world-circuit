# World Circuit RC9 · playable worlds · December 31

Working in native/project/arena. Native RC8 6ec8af02e577531b366bf9adae99d5c40380f906 plus RC9 readers and rehearsal. Same offline simulation owns gameplay/physics/saves. Render real 3D spaces around the moving players. No tablets, flat screenshots, face badges, placeholder blocks, independent simulation or new game. Reference native/models/boards/<mode>.js, native/project/screenings/<mode>.json frames[i][2] actual scene and .board, ../read03/<mode>.png from beta and src/games/<mode>/index.html at workroot, native/project/plates. Original approved art only, creative sculpted procedural geometry welcome. No external assets or music. No JS changes. No git.

## Godot 4.5.1 ABI

Script extends Node3D. No class_name. All game art is your children. Y up, +Z toward home camera. Engine provides shared environment, lights, perspective camera at kit.lens which you position, look_at and set fov, near, far. Aspect 5:3. Use real perspective, depth, contact shadows, parallax, cinematic warm highlights and a distinctive rich atmosphere. Fill edges. Keep play in central 79% height under top and bottom HUD. Pool meshes. Target under 200 nonactor draws, 95k scenery tris, lite under 90 draws.

- func setup(host:Node, low:bool)->void once per game. Save host in untyped var kit. No input, scene tree, file or save hooks.
- func play(view:Dictionary, shot:Dictionary, t:float, dt:float)->void receives fresh view=shot.board and presentation seconds plus dt, 0 when still. view.items rows [kind, x,y,w,h,angleDegrees,style,layer], JSON floats x,y centers, +Y down. view.size=[W,H], view.variant, view.phase. Use authoritative positions. Never mutate state. No heavy scene rebuilding per frame.
- func pick(uv:Vector2,force:bool)->Vector2 maps camera viewport 0..1 to normalized original board UV 0..1 via ray and your world transforms. Outside return Vector2(-1,-1) unless force (drag) then clamp.
- func at(uv:Vector2)->Vector3 maps normalized original board UV to the reference world plane. Needed for round-trip testing.
- func captions()->Array returns [variant title, objective (max 55 characters), true controls and keys (max 70)]. Use exact names and mechanics. Shared HUD adds mode, readout and time.

## Provided kit calls

Use explicit typed return variables as kit is untyped. Positions are Vector3 in local space of supplied parent. Color always Color, all dimensions in metres.

- kit.box(parent:Node, at:Vector3, size:Vector3, color:Color, metal:=0., glow:=0., bevel:=.035) -> MeshInstance3D with chamfers
- kit.orb(parent,at,size:Vector3,color,metal:=0.,glow:=0.) -> MeshInstance3D diameters
- kit.post(parent,at,radius:float,length:float,color,metal:=0.,glow:=0.) -> MeshInstance3D vertical cylinder
- kit.bar(parent,a:Vector3,b:Vector3,radius:float,color,metal:=0.,glow:=0.) -> MeshInstance3D
- kit.hoop(parent,at,radius:float,tube:float,color,metal:=0.,glow:=0.) -> MeshInstance3D horizontal torus, tube radius
- kit.mat(color,metal:=0.,glow:=0.) -> StandardMaterial3D shared cached, never mutate
- kit.signboard(parent,at,words:String,height:float,color) -> Label3D facing +Z
- kit.light(parent,at,color,power:float,radius:float) -> OmniLight3D. Max 3 extras
- kit.sky(top:Color,horizon:Color,ground:Color) -> void
- kit.actor(slot:String, name_id:String, feet:Vector3, facing:Vector3, height:float, action:String, t:float, strength:=1.) -> Node3D. Unique slot per play() call, unused slots hidden. facing is a vector, height is full standing. Actions idle, run, dash, jump, stretch, reach, celebrate, wave, stagger, bow, throw, catch, block, crouch. Your module applies jump height to feet from data. 1 to 4 performers max, use actual characters fox/cat/beetle/owl/lion/bear/tiger/frog/wolf/otter/eagle/leopard/panda/bat.
- kit.intersect_y(uv:Vector2,y:float) or kit.intersect_z(uv:Vector2,z:float) -> Vector3, Vector3.INF if parallel. kit.lens is Camera3D. kit.reduced is bool, disable decorative motion when true.
