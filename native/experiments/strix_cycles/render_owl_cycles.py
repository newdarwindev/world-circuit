import bpy
import math
import os
import sys
from mathutils import Vector


def log(message):
    print(f"STRIX_CYCLES {message}", flush=True)


args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if len(args) != 3:
    raise SystemExit("usage: blender -b --python render_owl_cycles.py -- INPUT_GLB OUTPUT_BLEND OUTPUT_PNG")
input_glb, output_blend, output_png = args

# A clean file keeps the scene reproducible and avoids state from user preferences.
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# Import only the single game asset supplied to the job.
bpy.ops.import_scene.gltf(filepath=input_glb)
model_objects = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
if not model_objects:
    raise RuntimeError("GLB import produced no mesh objects")

corners = [obj.matrix_world @ Vector(corner) for obj in model_objects for corner in obj.bound_box]
minimum = Vector(tuple(min(point[i] for point in corners) for i in range(3)))
maximum = Vector(tuple(max(point[i] for point in corners) for i in range(3)))
center = (minimum + maximum) * 0.5
largest = max(maximum[i] - minimum[i] for i in range(3))
if largest <= 0:
    raise RuntimeError("Imported owl has zero-sized bounds")
scale = 2.4 / largest
for obj in model_objects:
    obj.location = (obj.location - center) * scale
    obj.scale = obj.scale * scale
    obj.location.z += 1.2

# A dark studio scene makes the existing game asset readable without changing it.
ground_mat = bpy.data.materials.new("Stage | deep teal")
ground_mat.diffuse_color = (0.025, 0.105, 0.11, 1.0)
ground_mat.use_nodes = True
ground_bsdf = ground_mat.node_tree.nodes.get("Principled BSDF")
ground_bsdf.inputs["Base Color"].default_value = (0.018, 0.068, 0.078, 1.0)
ground_bsdf.inputs["Roughness"].default_value = 0.42
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -0.04))
ground = bpy.context.object
ground.name = "Studio ground"
ground.data.materials.append(ground_mat)

world = bpy.data.worlds.new("Studio world")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.11, 0.16, 0.20, 1.0)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.28
scene.world = world

def aim(obj, point):
    obj.rotation_euler = (Vector(point) - obj.location).to_track_quat("-Z", "Y").to_euler()

def area_light(name, location, power, color, size, target=(0, 0, 1.2)):
    data = bpy.data.lights.new(name, "AREA")
    data.energy = power
    data.color = color
    data.shape = "DISK"
    data.size = size
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    obj.location = location
    aim(obj, target)
    return obj

area_light("Key | warm softbox", (3.3, -4.5, 5.3), 650, (1.0, 0.72, 0.48), 4.0)
area_light("Fill | cool softbox", (-4.0, -2.5, 2.7), 420, (0.38, 0.72, 1.0), 3.2)
area_light("Rim | cyan", (1.0, 3.5, 4.5), 800, (0.18, 0.85, 1.0), 2.6)

camera_data = bpy.data.cameras.new("Camera")
camera = bpy.data.objects.new("Camera", camera_data)
scene.collection.objects.link(camera)
camera.location = (4.0, -7.2, 3.4)
aim(camera, (0, 0, 1.2))
camera_data.type = "ORTHO"
camera_data.ortho_scale = 4.9
scene.camera = camera

scene.render.engine = "CYCLES"
scene.cycles.device = "GPU"
scene.cycles.samples = 16
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 4
scene.render.resolution_x = 768
scene.render.resolution_y = 768
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.filepath = output_png
scene.render.film_transparent = False
scene.view_settings.view_transform = "AgX"

# Select CUDA explicitly and fail closed if Cycles cannot see an actual GPU.
prefs = bpy.context.preferences.addons["cycles"].preferences
prefs.compute_device_type = "CUDA"
prefs.get_devices()
gpu_devices = [device for device in prefs.devices if device.type != "CPU"]
if not gpu_devices:
    raise RuntimeError("Cycles CUDA enumeration returned no GPU; refusing CPU fallback")
for device in prefs.devices:
    device.use = device.type != "CPU"
    log(f"DEVICE name={device.name} type={device.type} enabled={device.use}")
scene.cycles.device = "GPU"
scene.render.threads_mode = "FIXED"
scene.render.threads = 2

log(f"ENGINE={scene.render.engine} CYCLES_DEVICE={scene.cycles.device} CPU_ENABLED=False SAMPLES={scene.cycles.samples}")
bpy.ops.wm.save_as_mainfile(filepath=output_blend)
log("RENDER_BEGIN")
bpy.ops.render.render(write_still=True)
if not os.path.isfile(output_png) or os.path.getsize(output_png) < 1000:
    raise RuntimeError("Blender render did not create a plausible PNG")
log(f"RENDER_OK path={output_png} bytes={os.path.getsize(output_png)}")
