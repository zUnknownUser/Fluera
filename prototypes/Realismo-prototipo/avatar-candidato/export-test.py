import bpy
from pathlib import Path
root = Path("/Users/lucas/Documents/Fluere/Realismo-prototipo/avatar-candidato")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=str(root / "Stylish Character.fbx"))
rig = bpy.data.objects["Game_engine"]
rig.scale = tuple(v * 0.1 for v in rig.scale)
for name in ("thigh_l", "thigh_r", "upperarm_l", "upperarm_r"):
    rig.pose.bones[name].rotation_mode = "XYZ"
for frame, phase in ((1, 0.0), (7, 1.0), (13, 0.0), (19, -1.0), (25, 0.0)):
    for name, value in (("thigh_l", 0.28), ("thigh_r", -0.28), ("upperarm_l", -0.14), ("upperarm_r", 0.14)):
        bone = rig.pose.bones[name]
        bone.rotation_euler.x = value * phase
        bone.keyframe_insert(data_path="rotation_euler", frame=frame)
bpy.context.scene.frame_start = 1
bpy.context.scene.frame_end = 25
bpy.context.scene.frame_set(1)
bpy.ops.wm.save_as_mainfile(filepath=str(root / "avatar-teste.blend"))
result = bpy.ops.wm.usd_export(filepath=str(root / "avatar-teste.usdz"), export_animation=True, export_armatures=True)
print("EXPORT", result)
