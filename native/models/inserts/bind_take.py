"""Attach the real game take to the corresponding imported armatures.

The glTF importer can roll bones differently from Godot. Compute the rigid
change of basis from rest heads, then transport their deformation matrices
rather than copying Euler angles. The pose track contains no guest content.
"""
from __future__ import annotations
import json
import math
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector


def transform(record):
    if len(record) != 12 or not all(math.isfinite(x) for x in record):
        raise ValueError("Expected a finite 3x4 rig transform")
    return Matrix([record[:4], record[4:8], record[8:], [0, 0, 0, 1]])


Y_TO_Z = Matrix.Rotation(math.pi / 2, 4, "X")


def register(rest, armature):
    """Uniform similarity, excluding reflections and non-uniform scaling."""
    heads = {bone.name: bone.head_local for bone in armature.data.bones}
    if not set(rest).issubset(heads):
        raise ValueError("Bone names absent from imported cast: " + repr(set(rest) - heads.keys()))
    g = np.array([list(m.translation) for m in rest.values()])
    b = np.array([list(heads[name]) for name in rest])
    x, y = g - g.mean(axis=0), b - b.mean(axis=0)
    u, _, vt = np.linalg.svd(y.T @ x)
    r = u @ vt
    if np.linalg.det(r) < 0:
        u[:, -1] *= -1
        r = u @ vt
    scale = (y * (x @ r.T)).sum() / (x*x).sum()
    t = b.mean(axis=0) - scale * (r @ g.mean(axis=0))
    error = np.linalg.norm((scale * g @ r.T + t) - b, axis=1).max()
    if error > 0.0002:
        raise ValueError("Rest pose mismatch of %.6f" % error)
    result = Matrix((scale*r).tolist()).to_4x4()
    result.translation = Vector(t.tolist())
    return result, float(error)


class BoundActor:
    def __init__(self, actor, rest):
        self.root = actor["root"]
        self.rig = actor["armature"]
        self.rig.animation_data_clear()
        self.root.animation_data_clear()
        self.root.matrix_world = Matrix.Identity(4)
        bpy.context.view_layer.update()
        self.source = self.rig.matrix_world.inverted()
        mats = {k: transform(v) for k, v in rest.items()}
        self.change, self.error = register(mats, self.rig)
        self.undo = self.change.inverted()
        self.trailing = {}
        for name, mat in mats.items():
            bone = self.rig.data.bones[name]
            self.trailing[name] = mat.inverted() @ self.undo @ bone.matrix_local

    def show(self, step):
        self.root.matrix_world = Y_TO_Z @ transform(step["world"]) @ self.undo @ self.source
        target = {name: self.change @ transform(step["pose"][name]) @ suffix
                  for name, suffix in self.trailing.items()}
        for pose in self.rig.pose.bones:
            if pose.name not in target:
                continue
            bone = pose.bone
            args = {}
            if bone.parent:
                args = {"parent_matrix": target[bone.parent.name],
                        "parent_matrix_local": bone.parent.matrix_local}
            pose.matrix_basis = bone.convert_local_to_pose(
                target[bone.name], bone.matrix_local, invert=True, **args)

    def deviation(self, step):
        rig = self.rig
        return max(((rig.matrix_world @ rig.pose.bones[key].head) -
                    (Y_TO_Z @ transform(step["world"]) @ transform(step["pose"][key])).translation).length
                   for key in self.trailing)
def bind(path: Path, scene, actors, tablet):
    take = json.loads(path.read_bytes())
    rows = take["frames"]
    if take.get("schema") != "wc-baked-poses/1" or take.get("fps") != 24 or len(rows) != 192:
        raise ValueError("Unexpected take format")
    if any(row["n"] != n or row["grips"] < 1 or row["error_m"] > .045
           for n, row in enumerate(rows, 1)):
        raise ValueError("The supplied take failed the grip test")
    tablet.animation_data_clear()
    bindings = {name: BoundActor(actor, take["rest"][name]) for name, actor in actors.items()}

    def show(shot, *unused):
        row = rows[shot.frame_current-1]
        tablet.matrix_world = Y_TO_Z @ transform(row["tablet"])
        for name, actor in bindings.items():
            actor.show(row[name])

    bpy.app.handlers.frame_change_pre.append(show)
    maximum = 0.0
    for f in (1, 23, 39, 56, 65, 78, 98, 110, 149, 192):
        scene.frame_set(f)
        bpy.context.view_layer.update()
        for name, actor in bindings.items():
            maximum = max(maximum, actor.deviation(rows[f-1][name]))
    scene.frame_set(1)
    print("RELAY JOINTS", round(maximum*1000, 4), "mm", flush=True)
    if maximum > .001:
        raise ValueError("Retargeting does not match source joint positions")
    return {"frames": len(rows), "capture_fps": take["fps"], "contact_frames": len(rows),
            "max_grip_distance_m": max(f["error_m"] for f in rows),
            "max_joint_deviation_m": maximum, "joint_check_samples": 10,
            "rest_fit": {n: a.error for n, a in bindings.items()}}
