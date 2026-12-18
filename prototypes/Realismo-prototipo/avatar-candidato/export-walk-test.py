import bpy
from pathlib import Path
from mathutils import Vector, Quaternion
root = Path("/Users/lucas/Documents/Fluere/Realismo-prototipo/avatar-candidato")
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=str(root / "Stylish Character.fbx"))
rig = bpy.data.objects["Game_engine"]
rig.scale = tuple(v * 0.1 for v in rig.scale)
bpy.context.view_layer.update()
skin = bpy.data.materials["makehumans"].node_tree.nodes.get("Principled BSDF")
skin.inputs["Base Color"].default_value = (0.38, 0.20, 0.12, 1.0)
skin.inputs["Roughness"].default_value = 0.65
def rotation(name, axis, angle):
    bone = rig.pose.bones[name]
    basis = rig.matrix_world.to_3x3() @ bone.bone.matrix_local.to_3x3()
    local_axis = (basis.inverted() @ Vector(axis)).normalized()
    return Quaternion(local_axis, angle)
def set_pose(name, quat, frame):
    bone = rig.pose.bones[name]
    bone.rotation_mode = "QUATERNION"
    bone.rotation_quaternion = quat
    bone.keyframe_insert(data_path="rotation_quaternion", frame=frame)
for frame, phase, left_knee, right_knee in ((1, 1.0, 0.0, 0.0), (7, 0.0, 0.35, 0.0), (13, -1.0, 0.0, 0.0), (19, 0.0, 0.0, 0.35), (25, 1.0, 0.0, 0.0)):
    for suffix, sign, knee in (("l", 1, left_knee), ("r", -1, right_knee)):
        thigh = "thigh_" + suffix
        calf = "calf_" + suffix
        arm = "upperarm_" + suffix
        set_pose(thigh, rotation(thigh, (1, 0, 0), 0.30 * phase * sign), frame)
        set_pose(calf, rotation(calf, (1, 0, 0), -knee), frame)
        arm_down = rotation(arm, (0, 1, 0), 0.48 * sign)
        arm_swing = rotation(arm, (1, 0, 0), -0.16 * phase * sign)
        set_pose(arm, arm_down @ arm_swing, frame)
bpy.context.scene.frame_start = 1
bpy.context.scene.frame_end = 25
bpy.context.scene.frame_set(1)
bpy.ops.wm.save_as_mainfile(filepath=str(root / "avatar-walk-test.blend"))
print("EXPORT", bpy.ops.wm.usd_export(filepath=str(root / "avatar-walk-test.usdz"), export_animation=True, export_armatures=True))
