#!/usr/bin/env python3
"""Real Blender 5.0.1 4K High-Poly, Cycles AO Baking, Auto-Rigging & 6-Animation GLB Pipeline for Godot 4 Mobile."""

import argparse
import math
import os
import sys
import tempfile

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector


WIDGET_KEYWORDS = (
    "wgt-",
    "wgt_",
    "cs_",
    "widget",
    "boneshape",
    "customshape",
    "rig_ui",
    "righelper",
    "cutter",
    "bool_",
    "cage_",
)

HERO_THEMES = {
    "boy2": {
        "outfit": (0.12, 0.25, 0.62),
        "pants": (0.08, 0.13, 0.24),
        "boots": (0.06, 0.07, 0.09),
        "accent": (0.18, 0.78, 0.98),
        "hair": (0.10, 0.13, 0.19),
        "skin": (0.96, 0.79, 0.67),
        "metallic": 0.14,
        "roughness": 0.48,
    },
    "fantasy": {
        "outfit": (0.05, 0.46, 0.35),
        "pants": (0.14, 0.10, 0.18),
        "boots": (0.24, 0.12, 0.06),
        "accent": (0.94, 0.74, 0.18),
        "hair": (0.76, 0.70, 0.96),
        "skin": (0.97, 0.82, 0.72),
        "metallic": 0.25,
        "roughness": 0.40,
    },
    "futuristic": {
        "outfit": (0.08, 0.12, 0.21),
        "pants": (0.05, 0.09, 0.16),
        "boots": (0.10, 0.15, 0.24),
        "accent": (0.04, 0.80, 0.96),
        "hair": (0.36, 0.85, 0.99),
        "skin": (0.96, 0.80, 0.70),
        "metallic": 0.46,
        "roughness": 0.28,
    },
    "golden": {
        "outfit": (0.84, 0.66, 0.19),
        "pants": (0.68, 0.50, 0.14),
        "boots": (0.45, 0.32, 0.09),
        "accent": (0.99, 0.93, 0.54),
        "hair": (0.95, 0.74, 0.22),
        "skin": (0.97, 0.82, 0.72),
        "metallic": 0.55,
        "roughness": 0.26,
    },
    "gothic": {
        "outfit": (0.29, 0.04, 0.13),
        "pants": (0.07, 0.05, 0.09),
        "boots": (0.05, 0.05, 0.06),
        "accent": (0.72, 0.15, 0.38),
        "hair": (0.14, 0.05, 0.11),
        "skin": (0.96, 0.84, 0.78),
        "metallic": 0.18,
        "roughness": 0.44,
    },
    "redtech": {
        "outfit": (0.74, 0.11, 0.14),
        "pants": (0.09, 0.09, 0.12),
        "boots": (0.07, 0.07, 0.09),
        "accent": (0.92, 0.94, 0.97),
        "hair": (0.13, 0.13, 0.16),
        "skin": (0.95, 0.79, 0.68),
        "metallic": 0.28,
        "roughness": 0.38,
    },
    "wedding": {
        "outfit": (0.95, 0.96, 0.99),
        "pants": (0.87, 0.89, 0.95),
        "boots": (0.83, 0.85, 0.91),
        "accent": (0.86, 0.74, 0.34),
        "hair": (0.97, 0.89, 0.69),
        "skin": (0.98, 0.83, 0.74),
        "metallic": 0.20,
        "roughness": 0.30,
    },
}


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    parser = argparse.ArgumentParser(description="Blender 5.0 4K Godot Pipeline")
    parser.add_argument("--input", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument(
        "--kind",
        default="prop",
        choices=(
            "hero",
            "sophia",
            "vehicle",
            "weapon",
            "city",
            "tree4k",
            "foliage",
            "lightpack",
            "prop",
        ),
    )
    parser.add_argument("--max-tris", type=int, default=75000)
    parser.add_argument("--max-tex", type=int, default=4096)
    parser.add_argument("--tex-dir", default="")
    parser.add_argument("--bake-res", type=int, default=2048)
    return parser.parse_args(argv)


def is_widget_name(name):
    low = (name or "").lower()
    return any(k in low for k in WIDGET_KEYWORDS)


def remove_object_safely(obj):
    if obj and obj.name in bpy.data.objects:
        bpy.data.objects.remove(obj, do_unlink=True)


def strip_world_hdri():
    for world in list(bpy.data.worlds):
        if getattr(world, "use_nodes", False) and world.node_tree:
            for node in list(world.node_tree.nodes):
                if node.type in ("TEX_ENVIRONMENT", "TEX_IMAGE"):
                    world.node_tree.nodes.remove(node)


def collect_armature_widget_objects():
    widgets = set()
    for obj in bpy.data.objects:
        if obj.type == "ARMATURE" and obj.pose:
            for pbone in obj.pose.bones:
                if getattr(pbone, "custom_shape", None):
                    widgets.add(pbone.custom_shape.name)
    return widgets


def ensure_view_layer_collections(layer_col):
    if is_widget_name(layer_col.name):
        layer_col.exclude = True
        return
    for child in layer_col.children:
        ensure_view_layer_collections(child)


def resolve_missing_textures(search_dirs):
    for d in search_dirs:
        if d and os.path.isdir(d):
            try:
                bpy.ops.file.find_missing_files(directory=d)
            except Exception as exc:
                print(f"[warn] find_missing_files({d}): {exc}")


def compute_bounds(meshes):
    min_v = Vector((1e9, 1e9, 1e9))
    max_v = Vector((-1e9, -1e9, -1e9))
    for obj in meshes:
        mw = obj.matrix_world
        for corner in obj.bound_box:
            wc = mw @ Vector(corner)
            min_v.x = min(min_v.x, wc.x)
            min_v.y = min(min_v.y, wc.y)
            min_v.z = min(min_v.z, wc.z)
            max_v.x = max(max_v.x, wc.x)
            max_v.y = max(max_v.y, wc.y)
            max_v.z = max(max_v.z, wc.z)
    return min_v, max_v, max_v - min_v


def select_lightpack_cluster():
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if len(meshes) <= 5:
        return
    best_obj = None
    best_h = -1.0
    for o in meshes:
        _, _, sz = compute_bounds([o])
        score = sz.z - max(sz.x, sz.y) * 0.2
        if score > best_h:
            best_h = score
            best_obj = o
    if not best_obj:
        return
    bmin, bmax, bsz = compute_bounds([best_obj])
    cx = (bmin.x + bmax.x) * 0.5
    cy = (bmin.y + bmax.y) * 0.5
    rad = max(1.6, max(bsz.x, bsz.y) * 1.45)
    keep = set()
    for o in meshes:
        omin, omax, _ = compute_bounds([o])
        ocx = (omin.x + omax.x) * 0.5
        ocy = (omin.y + omax.y) * 0.5
        if math.hypot(ocx - cx, ocy - cy) <= rad:
            keep.add(o.name)
    for o in list(meshes):
        if o.name not in keep:
            remove_object_safely(o)


def clean_scene(kind):
    ensure_view_layer_collections(bpy.context.view_layer.layer_collection)
    widgets = collect_armature_widget_objects()

    for obj in list(bpy.data.objects):
        if obj.type in ("CAMERA", "LIGHT", "SPEAKER", "LIGHT_PROBE"):
            remove_object_safely(obj)
        elif obj.name in widgets or is_widget_name(obj.name):
            remove_object_safely(obj)

    visible_meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.visible_get()]
    if not visible_meshes:
        for obj in bpy.data.objects:
            if obj.type == "MESH" and not is_widget_name(obj.name):
                obj.hide_viewport = False
                obj.hide_render = False

    # Keep animated Sophia skeleton intact; bake modifiers into geometry on static/unrigged imports
    if kind != "sophia":
        for obj in list(bpy.data.objects):
            if obj.type != "MESH" or not obj.visible_get():
                continue
            for mod in obj.modifiers:
                if mod.type == "SUBSURF":
                    mod.levels = min(mod.levels, 1)
                    mod.render_levels = min(mod.render_levels, 1)

        convertible = [
            o
            for o in bpy.data.objects
            if o.visible_get() and o.type in ("MESH", "CURVE", "SURFACE", "META", "FONT")
        ]
        for obj in convertible:
            if obj.name not in bpy.data.objects:
                continue
            try:
                if obj.data and obj.data.users > 1:
                    obj.data = obj.data.copy()
                bpy.ops.object.select_all(action="DESELECT")
                obj.select_set(True)
                bpy.context.view_layer.objects.active = obj
                bpy.ops.object.convert(target="MESH")
            except Exception as exc:
                print(f"[warn] convert {obj.name}: {exc}")

        bpy.ops.object.select_all(action="DESELECT")
        meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.visible_get()]
        for obj in meshes:
            obj.select_set(True)
        if meshes:
            bpy.context.view_layer.objects.active = meshes[0]
            try:
                bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
            except Exception:
                pass

        for obj in list(bpy.data.objects):
            if obj.type != "MESH" or not obj.visible_get() or len(obj.data.vertices) == 0:
                remove_object_safely(obj)
    else:
        for obj in list(bpy.data.objects):
            if obj.type not in ("MESH", "ARMATURE") or not obj.visible_get():
                remove_object_safely(obj)

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if kind in ("hero", "prop") and len(meshes) >= 2:
        for obj in list(meshes):
            _, _, sz = compute_bounds([obj])
            low = obj.name.lower()
            thin_dim = min(sz.x, sz.y, sz.z)
            wide_dim = max(sz.x, sz.y, sz.z, 1e-4)
            is_plane_like = (low == "plane" or "backdrop" in low or "studio" in low) and thin_dim < wide_dim * 0.12
            is_huge_floor = max(sz.x, sz.y) > 3.5 and sz.z < max(sz.x, sz.y) * 0.15
            if is_plane_like or is_huge_floor:
                print(f"[info] Dropped studio plane: {obj.name}")
                remove_object_safely(obj)

    if kind == "city":
        for obj in list(bpy.data.objects):
            if obj.type == "MESH" and obj.name.lower() in ("watter", "water", "ocean"):
                remove_object_safely(obj)

    if kind == "lightpack":
        select_lightpack_cluster()

    if kind in ("city", "foliage", "tree4k"):
        ms = [o for o in bpy.data.objects if o.type == "MESH"]
        _, _, csz = compute_bounds(ms) if ms else (None, None, Vector((1, 1, 1)))
        weld_dist = max(csz.x, csz.y, 1.0) * 0.0012 if kind == "city" else 0.0015
        for obj in ms:
            try:
                if kind == "city":
                    while len(obj.data.uv_layers) > 0:
                        obj.data.uv_layers.remove(obj.data.uv_layers[0])
                bm = bmesh.new()
                bm.from_mesh(obj.data)
                bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=weld_dist)
                bm.to_mesh(obj.data)
                bm.free()
                obj.data.update()
            except Exception as exc:
                print(f"[warn] weld {obj.name}: {exc}")

    for obj in [o for o in bpy.data.objects if o.type == "MESH"]:
        if len(obj.data.materials) == 0:
            mat = bpy.data.materials.new(name=f"PBR_{kind}")
            mat.use_nodes = True
            obj.data.materials.append(mat)


def count_total_tris():
    total = 0
    for obj in [o for o in bpy.data.objects if o.type == "MESH"]:
        obj.data.calc_loop_triangles()
        total += len(obj.data.loop_triangles)
    return total


def decimate_scene(max_tris, kind):
    if kind == "sophia":
        # Preserve Sophia's rigged weights carefully unless astronomically huge
        total_tris = count_total_tris()
        print(f"[info] Sophia triangles preserved: {total_tris}")
        return total_tris

    total_tris = count_total_tris()
    print(f"[info] Pre-decimate triangles: {total_tris} (high-detail budget {max_tris})")
    if total_tris <= max_tris or total_tris == 0:
        return total_tris

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if kind == "city":
        for obj in meshes:
            if len(obj.data.polygons) < 40:
                continue
            try:
                mod = obj.modifiers.new(name="Planar", type="DECIMATE")
                mod.decimate_type = "DISSOLVE"
                mod.angle_limit = math.radians(6.5)
                mod.use_dissolve_boundaries = True
                bpy.ops.object.select_all(action="DESELECT")
                obj.select_set(True)
                bpy.context.view_layer.objects.active = obj
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception:
                pass
        total_tris = count_total_tris()
        if total_tris <= max_tris:
            return total_tris

    for pass_idx in range(2):
        total_tris = count_total_tris()
        if total_tris <= max_tris * 1.05:
            break
        fixed = 0
        decim = 0
        for obj in meshes:
            if len(obj.data.polygons) < 48:
                fixed += len(obj.data.loop_triangles)
            else:
                decim += len(obj.data.loop_triangles)
        if decim <= 0:
            break
        avail = max(800, max_tris - fixed)
        ratio = max(0.012, min(0.95, float(avail) / float(decim)))
        for obj in meshes:
            if len(obj.data.polygons) < 48:
                continue
            try:
                mod = obj.modifiers.new(name=f"HighDetailDecim{pass_idx}", type="DECIMATE")
                mod.decimate_type = "COLLAPSE"
                mod.ratio = ratio
                bpy.ops.object.select_all(action="DESELECT")
                obj.select_set(True)
                bpy.context.view_layer.objects.active = obj
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception as exc:
                print(f"[warn] decimate {obj.name}: {exc}")

    # Smooth normals on high-poly characters and vehicles
    if kind in ("hero", "vehicle", "weapon"):
        for obj in meshes:
            try:
                for p in obj.data.polygons:
                    p.use_smooth = True
            except Exception:
                pass

    after_tris = count_total_tris()
    print(f"[info] Post-decimate triangles: {after_tris}")
    return after_tris


def normalize_world_bounds(kind, in_path):
    if kind == "sophia":
        return

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if not meshes:
        return
    min_v, max_v, size = compute_bounds(meshes)

    if kind in ("vehicle", "weapon") and size.x > size.y * 1.15:
        pivot_center = Vector(((min_v.x + max_v.x) * 0.5, (min_v.y + max_v.y) * 0.5, min_v.z))
        bpy.ops.object.select_all(action="DESELECT")
        for obj in meshes:
            offset = obj.location - pivot_center
            obj.location = Vector((-offset.y, offset.x, offset.z)) + pivot_center
            obj.rotation_euler.z += math.pi * 0.5
            obj.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
        min_v, max_v, size = compute_bounds(meshes)

    if kind == "hero":
        # Ensure character stands upright, left-right spans X, toes point -Y (glTF +Z forward)
        if size.y > size.x * 1.28:
            pivot_center = Vector(((min_v.x + max_v.x) * 0.5, (min_v.y + max_v.y) * 0.5, min_v.z))
            bpy.ops.object.select_all(action="DESELECT")
            for obj in meshes:
                offset = obj.location - pivot_center
                obj.location = Vector((offset.y, -offset.x, offset.z)) + pivot_center
                obj.rotation_euler.z -= math.pi * 0.5
                obj.select_set(True)
            bpy.context.view_layer.objects.active = meshes[0]
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
            min_v, max_v, size = compute_bounds(meshes)

        foot_ys = []
        foot_cut = min_v.z + 0.12 * size.z
        mid_y = (min_v.y + max_v.y) * 0.5
        for obj in meshes:
            mw = obj.matrix_world
            for v in obj.data.vertices:
                wc = mw @ v.co
                if wc.z <= foot_cut:
                    foot_ys.append(wc.y - mid_y)
        if foot_ys and (sum(foot_ys) / len(foot_ys)) > 0.008:
            pivot_center = Vector(((min_v.x + max_v.x) * 0.5, mid_y, min_v.z))
            bpy.ops.object.select_all(action="DESELECT")
            for obj in meshes:
                offset = obj.location - pivot_center
                obj.location = Vector((-offset.x, -offset.y, offset.z)) + pivot_center
                obj.rotation_euler.z += math.pi
                obj.select_set(True)
            bpy.context.view_layer.objects.active = meshes[0]
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
            min_v, max_v, size = compute_bounds(meshes)

    center_xy = Vector(((min_v.x + max_v.x) * 0.5, (min_v.y + max_v.y) * 0.5, min_v.z))
    if kind == "weapon":
        center_xy.z = (min_v.z + max_v.z) * 0.5

    scale_factor = 1.0
    if kind == "hero" and size.z > 1e-4:
        scale_factor = 1.75 / size.z
    elif kind == "vehicle":
        horiz_max = max(size.x, size.y, 1e-4)
        target_len = 5.2 if "fbx" in os.path.basename(in_path).lower() else 4.65
        scale_factor = target_len / horiz_max
    elif kind == "weapon":
        dim_max = max(size.x, size.y, size.z, 1e-4)
        scale_factor = 0.85 / dim_max
    elif kind == "tree4k":
        scale_factor = 8.4 / max(size.z, 1e-4)
    elif kind == "foliage":
        scale_factor = 0.68 / max(size.z, 1e-4)
    elif kind == "city":
        horiz_max = max(size.x, size.y, 1e-4)
        scale_factor = 175.0 / horiz_max
    elif kind == "lightpack":
        scale_factor = 5.0 / max(size.z, 1e-4)
    elif kind == "prop":
        dim_max = max(size.x, size.y, size.z, 1e-4)
        if dim_max > 1.8 or dim_max < 0.08:
            scale_factor = 0.72 / dim_max

    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.location = (obj.location - center_xy) * scale_factor
        obj.scale = obj.scale * scale_factor
        obj.select_set(True)
    if meshes:
        bpy.context.view_layer.objects.active = meshes[0]
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    _, _, final_sz = compute_bounds(meshes)
    print(f"[info] Bounds(m): X={final_sz.x:.2f} Y={final_sz.y:.2f} Z={final_sz.z:.2f}, meshes={len(meshes)}")


def has_valid_image_texture(mat):
    if not getattr(mat, "use_nodes", False) or not mat.node_tree:
        return False
    for node in mat.node_tree.nodes:
        if node.type == "TEX_IMAGE" and node.image is not None:
            try:
                if node.image.size[0] > 0 and node.image.size[1] > 0:
                    return True
            except Exception:
                pass
    return False


def get_hero_theme(in_path):
    low = os.path.basename(in_path).lower()
    for key, theme in HERO_THEMES.items():
        if key in low:
            return theme
    return HERO_THEMES["fantasy"]


def bake_untextured_hero_cycles(in_path, bake_res):
    """For .blend heroes lacking external .fbm JPGs: bake 2K Cycles AO + Micro-Cloth/Skin/Hair texture cleanly."""
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if not meshes:
        return
    if any(has_valid_image_texture(mat) for o in meshes for mat in o.data.materials):
        return

    theme = get_hero_theme(in_path)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 6
    scene.cycles.use_denoising = False

    # Build clean non-overlapping UV map across hero geometry + vertex-zone color attr
    for obj in meshes:
        mesh = obj.data
        vcol = mesh.color_attributes.get("BakeCol") or mesh.color_attributes.new(
            name="BakeCol", type="BYTE_COLOR", domain="CORNER"
        )
        mesh.color_attributes.active_color = vcol
        verts = mesh.vertices
        for poly in mesh.polygons:
            for li in poly.loop_indices:
                vi = mesh.loops[li].vertex_index
                co = verts[vi].co
                z = co.z
                r_xy = math.hypot(co.x, co.y)
                if z < 0.22:
                    base = theme["boots"]
                elif z < 0.64:
                    base = theme["pants"] if r_xy < 0.22 else theme["outfit"]
                elif z < 1.37:
                    if 0.88 <= z <= 0.96 or (1.26 <= z <= 1.37 and r_xy < 0.14):
                        base = theme["accent"]
                    elif r_xy > 0.20 and z > 0.95:
                        base = theme["skin"] if z < 1.15 and abs(co.x) > 0.24 else theme["outfit"]
                    else:
                        base = theme["outfit"]
                elif z < 1.56:
                    if abs(co.x) < 0.115 and co.y < 0.065 and z > 1.38:
                        base = theme["skin"]
                    else:
                        base = theme["hair"]
                else:
                    base = theme["hair"]
                vcol.data[li].color = (base[0], base[1], base[2], 1.0)

        bake_uv = mesh.uv_layers.get("BakeUV") or mesh.uv_layers.new(name="BakeUV")
        mesh.uv_layers.active = bake_uv
        bake_uv.active_render = True
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        try:
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.008)
            bpy.ops.object.mode_set(mode="OBJECT")
        except Exception as exc:
            try:
                bpy.ops.object.mode_set(mode="OBJECT")
            except Exception:
                pass
            print(f"[warn] smart_project {obj.name}: {exc}")

    # Create Cycles AO + Noise Micro-Fabric -> Bake Image -> Pack as PBR Albedo!
    img_name = f"{os.path.splitext(os.path.basename(in_path))[0]}_Baked2K"
    baked_img = bpy.data.images.new(name=img_name, width=bake_res, height=bake_res)

    for obj in meshes:
        for mat in obj.data.materials:
            mat.use_nodes = True
            nt = mat.node_tree
            nt.nodes.clear()
            out_n = nt.nodes.new("ShaderNodeOutputMaterial")
            emit_n = nt.nodes.new("ShaderNodeEmission")
            attr_n = nt.nodes.new("ShaderNodeAttribute")
            attr_n.attribute_name = "BakeCol"
            ao_n = nt.nodes.new("ShaderNodeAmbientOcclusion")
            ao_n.samples = 4
            ao_n.inputs["Distance"].default_value = 0.22
            noise_n = nt.nodes.new("ShaderNodeTexNoise")
            noise_n.inputs["Scale"].default_value = 65.0
            noise_n.inputs["Detail"].default_value = 4.0
            ramp_n = nt.nodes.new("ShaderNodeValToRGB")
            ramp_n.color_ramp.elements[0].color = (0.90, 0.90, 0.90, 1.0)
            ramp_n.color_ramp.elements[1].color = (1.06, 1.06, 1.06, 1.0)

            mix1 = nt.nodes.new("ShaderNodeMix")
            mix1.data_type = "RGBA"
            mix1.blend_type = "MULTIPLY"
            mix1.inputs["Factor"].default_value = 0.72

            mix2 = nt.nodes.new("ShaderNodeMix")
            mix2.data_type = "RGBA"
            mix2.blend_type = "MULTIPLY"
            mix2.inputs["Factor"].default_value = 0.45

            tex_target = nt.nodes.new("ShaderNodeTexImage")
            tex_target.image = baked_img
            nt.nodes.active = tex_target

            nt.links.new(attr_n.outputs["Color"], mix1.inputs[6])
            nt.links.new(ao_n.outputs["AO"], mix1.inputs[7])
            nt.links.new(noise_n.outputs["Fac"], ramp_n.inputs["Fac"])
            nt.links.new(mix1.outputs[2], mix2.inputs[6])
            nt.links.new(ramp_n.outputs["Color"], mix2.inputs[7])
            nt.links.new(mix2.outputs[2], emit_n.inputs["Color"])
            nt.links.new(emit_n.outputs["Emission"], out_n.inputs["Surface"])

    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    baked_ok = False
    try:
        scene.render.bake.margin = 8
        scene.render.bake.use_clear = True
        bpy.ops.object.bake(type="EMIT")
        tmp_png = os.path.join(tempfile.mkdtemp(prefix="bake_"), f"{img_name}.jpg")
        baked_img.filepath_raw = tmp_png
        baked_img.file_format = "JPEG"
        baked_img.save()
        baked_img.filepath = tmp_png
        baked_img.reload()
        baked_img.pack()
        baked_ok = True
        print(f"[info] Baked {bake_res}px Cycles AO+Fabric albedo for {os.path.basename(in_path)}")
    except Exception as exc:
        print(f"[warn] Cycles bake fallback to VertexColor ({exc})")

    # Switch shader cleanly back to Principled BSDF wired to baked 2K image (or BakeCol if fallback)
    for obj in meshes:
        for mat in obj.data.materials:
            nt = mat.node_tree
            nt.nodes.clear()
            out_n = nt.nodes.new("ShaderNodeOutputMaterial")
            bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
            bsdf.inputs["Metallic"].default_value = theme["metallic"]
            bsdf.inputs["Roughness"].default_value = theme["roughness"]
            if baked_ok:
                tex = nt.nodes.new("ShaderNodeTexImage")
                tex.image = baked_img
                nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
            else:
                vcol = nt.nodes.new("ShaderNodeVertexColor")
                vcol.layer_name = "BakeCol"
                nt.links.new(vcol.outputs["Color"], bsdf.inputs["Base Color"])
            nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])
        if baked_ok:
            while len(obj.data.uv_layers) > 1:
                for uv in list(obj.data.uv_layers):
                    if uv.name != "BakeUV":
                        obj.data.uv_layers.remove(uv)
                        break
            if "BakeCol" in obj.data.color_attributes:
                obj.data.color_attributes.remove(obj.data.color_attributes["BakeCol"])


def style_materials(kind, in_path, tex_dir, bake_res):
    in_low = os.path.basename(in_path).lower()

    if kind == "sophia":
        # Wire Sophia's REAL 4K RenderPeople textures (dif, norm, gloss)
        img_dif = None
        img_norm = None
        img_gloss = None
        if tex_dir and os.path.isdir(tex_dir):
            for fn in os.listdir(tex_dir):
                fl = fn.lower()
                fp = os.path.join(tex_dir, fn)
                if fl.endswith("_dif.jpg"):
                    img_dif = bpy.data.images.load(fp, check_existing=True)
                elif fl.endswith("_norm.jpg"):
                    img_norm = bpy.data.images.load(fp, check_existing=True)
                    img_norm.colorspace_settings.name = "Non-Color"
                elif fl.endswith("_gloss.jpg"):
                    img_gloss = bpy.data.images.load(fp, check_existing=True)
                    img_gloss.colorspace_settings.name = "Non-Color"
        for mat in bpy.data.materials:
            mat.use_nodes = True
            nt = mat.node_tree
            nt.nodes.clear()
            out_n = nt.nodes.new("ShaderNodeOutputMaterial")
            bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
            bsdf.inputs["Roughness"].default_value = 0.52
            if img_dif:
                t = nt.nodes.new("ShaderNodeTexImage")
                t.image = img_dif
                nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
            if img_norm:
                tn = nt.nodes.new("ShaderNodeTexImage")
                tn.image = img_norm
                nm = nt.nodes.new("ShaderNodeNormalMap")
                nm.inputs["Strength"].default_value = 0.9
                nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
                nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
            if img_gloss:
                tg = nt.nodes.new("ShaderNodeTexImage")
                tg.image = img_gloss
                inv = nt.nodes.new("ShaderNodeInvert")
                nt.links.new(tg.outputs["Color"], inv.inputs["Color"])
                nt.links.new(inv.outputs["Color"], bsdf.inputs["Roughness"])
            nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])
        return

    if kind == "tree4k" and tex_dir and os.path.isdir(tex_dir):
        c_img = n_img = r_img = None
        for fn in os.listdir(tex_dir):
            fp = os.path.join(tex_dir, fn)
            if "4k-jpg_color" in fn.lower():
                c_img = bpy.data.images.load(fp, check_existing=True)
            elif "4k-jpg_normalgl" in fn.lower():
                n_img = bpy.data.images.load(fp, check_existing=True)
                n_img.colorspace_settings.name = "Non-Color"
            elif "4k-jpg_roughness" in fn.lower():
                r_img = bpy.data.images.load(fp, check_existing=True)
                r_img.colorspace_settings.name = "Non-Color"
        for obj in [o for o in bpy.data.objects if o.type == "MESH"]:
            if "tree" in obj.name.lower() or "bark" in obj.name.lower():
                for mat in obj.data.materials:
                    if not has_valid_image_texture(mat) and c_img:
                        mat.use_nodes = True
                        nt = mat.node_tree
                        nt.nodes.clear()
                        out_n = nt.nodes.new("ShaderNodeOutputMaterial")
                        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
                        tc = nt.nodes.new("ShaderNodeTexImage")
                        tc.image = c_img
                        nt.links.new(tc.outputs["Color"], bsdf.inputs["Base Color"])
                        if n_img:
                            tn = nt.nodes.new("ShaderNodeTexImage")
                            tn.image = n_img
                            nm = nt.nodes.new("ShaderNodeNormalMap")
                            nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
                            nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
                        if r_img:
                            tr = nt.nodes.new("ShaderNodeTexImage")
                            tr.image = r_img
                            nt.links.new(tr.outputs["Color"], bsdf.inputs["Roughness"])
                        nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])

    if kind == "hero":
        bake_untextured_hero_cycles(in_path, bake_res)
        return

    city_palette = [
        (0.11, 0.22, 0.36),
        (0.20, 0.26, 0.33),
        (0.28, 0.33, 0.40),
        (0.24, 0.24, 0.28),
        (0.39, 0.45, 0.52),
        (0.34, 0.32, 0.30),
        (0.08, 0.14, 0.22),
    ]

    for idx, mat in enumerate(bpy.data.materials):
        if has_valid_image_texture(mat):
            continue
        mname = (mat.name or "").lower()
        mat.use_nodes = True
        nt = mat.node_tree
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        existing_col = None
        if bsdf and not bsdf.inputs["Base Color"].is_linked:
            c = bsdf.inputs["Base Color"].default_value
            if not (abs(c[0] - 0.8) < 0.02 and abs(c[1] - 0.8) < 0.02 and abs(c[2] - 0.8) < 0.02):
                existing_col = (c[0], c[1], c[2])

        nt.nodes.clear()
        out_n = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        col = existing_col or (0.45, 0.48, 0.52)
        met = 0.25
        rough = 0.50
        emit_col = None

        if kind == "vehicle":
            if "cascavel" in mname or "fbx" in in_low:
                if "tire" in mname or "wheel" in mname or "rubber" in mname:
                    col, met, rough = (0.05, 0.06, 0.07), 0.05, 0.88
                elif "element" in mname or "gun" in mname or "hatch" in mname:
                    col, met, rough = (0.16, 0.19, 0.15), 0.70, 0.34
                else:
                    col, met, rough = (0.24, 0.31, 0.14), 0.40, 0.48
            elif "r8" in in_low:
                if "tire" in mname or "wheel" in mname or "black" in mname:
                    col, met, rough = (0.05, 0.06, 0.08), 0.1, 0.82
                elif "glass" in mname or "window" in mname:
                    col, met, rough = (0.05, 0.08, 0.14), 0.90, 0.05
                elif "chrome" in mname or "rim" in mname:
                    col, met, rough = (0.86, 0.89, 0.94), 0.96, 0.08
                else:
                    col, met, rough = (0.80, 0.07, 0.09), 0.82, 0.15
            else:
                if "paint_main" in mname or "body" in mname:
                    col, met, rough = (0.06, 0.28, 0.86), 0.84, 0.14
                elif "paint_black" in mname or "carbon" in mname or "grille" in mname:
                    col, met, rough = (0.06, 0.07, 0.09), 0.40, 0.24
                elif "glass" in mname or "windshield" in mname:
                    col, met, rough = (0.04, 0.07, 0.12), 0.88, 0.05
                elif "chrome" in mname or "metal" in mname:
                    col, met, rough = (0.88, 0.91, 0.96), 0.96, 0.07
                elif "brake" in mname or "tail" in mname:
                    col, met, rough = (0.85, 0.08, 0.08), 0.30, 0.22
                elif "rubber" in mname or "tire" in mname:
                    col, met, rough = (0.04, 0.04, 0.05), 0.05, 0.85
                elif existing_col:
                    col = existing_col
                else:
                    col, met, rough = (0.12, 0.24, 0.62), 0.72, 0.24
        elif kind == "weapon":
            if "wood" in mname:
                col, met, rough = (0.48, 0.18, 0.07), 0.05, 0.46
            elif "glass" in mname:
                col, met, rough = (0.04, 0.48, 0.76), 0.88, 0.08
            else:
                col, met, rough = (0.14, 0.16, 0.18), 0.84, 0.32
        elif kind == "city":
            col = city_palette[idx % len(city_palette)]
            met, rough = 0.42, 0.34
        elif kind in ("foliage", "tree4k"):
            col, met, rough = (0.12, 0.32, 0.14), 0.0, 0.78
        elif kind == "lightpack":
            if existing_col and (existing_col[0] > 0.65 or existing_col[1] > 0.55):
                col = existing_col
                emit_col = (1.0, 0.88, 0.45, 1.0)
                met, rough = 0.1, 0.22
            else:
                col = existing_col or (0.15, 0.18, 0.22)
                met, rough = 0.70, 0.32

        bsdf.inputs["Base Color"].default_value = (col[0], col[1], col[2], 1.0)
        bsdf.inputs["Metallic"].default_value = met
        bsdf.inputs["Roughness"].default_value = rough
        if emit_col and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emit_col
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = 2.4
        nt.links.new(bsdf.outputs["BSDF"], out_n.inputs["Surface"])


def build_rig_and_6_animations():
    """Programmatically attach a clean 13-bone Humanoid Skeleton + 6 NLA tracks (Idle, Walk, Run, Jump, Drive, Aim) for Godot 4."""
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if not meshes:
        return
    min_v, max_v, size = compute_bounds(meshes)
    H = size.z or 1.75

    # Measure arm span across chest/shoulder zone (0.95..1.45) to detect T-pose vs A-pose
    arm_xs = []
    for o in meshes:
        mw = o.matrix_world
        for v in o.data.vertices:
            wc = mw @ v.co
            if 0.92 <= wc.z <= 1.48:
                arm_xs.append(wc.x)
    arm_span = (max(arm_xs) - min(arm_xs)) if arm_xs else size.x
    is_tpose = arm_span > 0.92
    print(f"[info] Auto-rigging hero: is_tpose={is_tpose} arm_span={arm_span:.2f}")

    arm_data = bpy.data.armatures.new("HeroSkeleton")
    arm_obj = bpy.data.objects.new("HeroSkeleton", arm_data)
    bpy.context.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    eb = arm_data.edit_bones

    def add_bone(name, head, tail, parent=None):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        b.roll = 0.0
        if parent:
            b.parent = parent
        return b

    hips = add_bone("Hips", (0, 0, 0.48 * H), (0, 0, 0.56 * H))
    spine = add_bone("Spine", (0, 0, 0.56 * H), (0, 0, 0.77 * H), hips)
    add_bone("Head", (0, 0, 0.77 * H), (0, 0, 0.97 * H), spine)

    thigh_l = add_bone("UpperLeg.L", (-0.06 * H, 0, 0.48 * H), (-0.06 * H, 0, 0.25 * H), hips)
    add_bone("LowerLeg.L", (-0.06 * H, 0, 0.25 * H), (-0.06 * H, 0, 0.02 * H), thigh_l)
    thigh_r = add_bone("UpperLeg.R", (0.06 * H, 0, 0.48 * H), (0.06 * H, 0, 0.25 * H), hips)
    add_bone("LowerLeg.R", (0.06 * H, 0, 0.25 * H), (0.06 * H, 0, 0.02 * H), thigh_r)

    if is_tpose:
        arm_l = add_bone("UpperArm.L", (-0.11 * H, 0, 0.76 * H), (-0.25 * H, 0, 0.76 * H), spine)
        add_bone("ForeArm.L", (-0.25 * H, 0, 0.76 * H), (-0.39 * H, 0, 0.76 * H), arm_l)
        arm_r = add_bone("UpperArm.R", (0.11 * H, 0, 0.76 * H), (0.25 * H, 0, 0.76 * H), spine)
        add_bone("ForeArm.R", (0.25 * H, 0, 0.76 * H), (0.39 * H, 0, 0.76 * H), arm_r)
    else:
        arm_l = add_bone("UpperArm.L", (-0.10 * H, 0, 0.76 * H), (-0.17 * H, 0, 0.61 * H), spine)
        add_bone("ForeArm.L", (-0.17 * H, 0, 0.61 * H), (-0.22 * H, 0, 0.47 * H), arm_l)
        arm_r = add_bone("UpperArm.R", (0.10 * H, 0, 0.76 * H), (0.17 * H, 0, 0.61 * H), spine)
        add_bone("ForeArm.R", (0.17 * H, 0, 0.61 * H), (0.22 * H, 0, 0.47 * H), arm_r)

    bpy.ops.object.mode_set(mode="OBJECT")

    # Assign capsule vertex weights to every vertex group cleanly
    for obj in meshes:
        mesh = obj.data
        obj.parent = arm_obj
        mod = obj.modifiers.new(name="ArmatureRig", type="ARMATURE")
        mod.object = arm_obj
        vgs = {}
        for bname in (
            "Hips", "Spine", "Head",
            "UpperLeg.L", "LowerLeg.L", "UpperLeg.R", "LowerLeg.R",
            "UpperArm.L", "ForeArm.L", "UpperArm.R", "ForeArm.R",
        ):
            vgs[bname] = obj.vertex_groups.get(bname) or obj.vertex_groups.new(name=bname)

        def sstep(e0, e1, x):
            t = max(0.0, min(1.0, (x - e0) / max(1e-6, e1 - e0)))
            return t * t * (3.0 - 2.0 * t)

        mw = obj.matrix_world
        for v in mesh.vertices:
            wc = mw @ v.co
            ny = max(0.0, min(1.0, wc.z / H))
            ax = abs(wc.x)
            weights = {}
            if ny < 0.49:
                seam = sstep(0.015 * H, 0.045 * H, ax)
                waist = sstep(0.39, 0.49, ny)
                knee = 1.0 - sstep(0.18, 0.30, ny)
                tl = "UpperLeg.L" if wc.x < 0 else "UpperLeg.R"
                sl = "LowerLeg.L" if wc.x < 0 else "LowerLeg.R"
                hw = max(1.0 - seam, waist * 0.65)
                rem = max(0.0, 1.0 - hw)
                weights["Hips"] = hw
                weights[tl] = rem * (1.0 - knee)
                weights[sl] = rem * knee
            elif ny >= 0.77:
                # Top of shoulder/arms extend outward past 0.13*H -> assign to Arm/ForeArm so T-pose arms never pin to Spine
                aside = sstep(0.125 * H, 0.175 * H, ax) if ax > 0.125 * H else 0.0
                hblend = sstep(0.77, 0.85, ny) * (1.0 - aside)
                weights["Spine"] = max(0.0, 1.0 - hblend - aside) * (1.0 - aside)
                weights["Head"] = hblend
                if aside > 0.0:
                    wide = sstep(0.21 * H, 0.28 * H, ax)
                    al = "UpperArm.L" if wc.x < 0 else "UpperArm.R"
                    fl = "ForeArm.L" if wc.x < 0 else "ForeArm.R"
                    weights[al] = aside * (1.0 - wide)
                    weights[fl] = aside * wide
            else:
                armf = sstep(0.105 * H, 0.165 * H, ax)
                hipsp = sstep(0.49, 0.60, ny)
                wide = sstep(0.21 * H, 0.28 * H, ax)
                elbow = max(1.0 - sstep(0.56, 0.65, ny), wide)
                al = "UpperArm.L" if wc.x < 0 else "UpperArm.R"
                fl = "ForeArm.L" if wc.x < 0 else "ForeArm.R"
                tw = 1.0 - armf
                weights["Hips"] = tw * (1.0 - hipsp)
                weights["Spine"] = tw * hipsp
                weights[al] = armf * (1.0 - elbow)
                weights[fl] = armf * elbow
            tot = sum(weights.values()) or 1.0
            for k, val in weights.items():
                if val > 1e-4:
                    vgs[k].add([v.index], val / tot, "REPLACE")

    # Helper converting World-space Euler swing/drop into exact bone local rotation!
    rest_mats = {b.name: b.matrix_local.to_3x3() for b in arm_data.bones}

    def set_world_rot(pbone, rx_deg=0.0, ry_deg=0.0, rz_deg=0.0):
        # Applied in world order: drop (Y), pitch (X), yaw (Z)
        rw = (
            Matrix.Rotation(math.radians(rz_deg), 3, "Z")
            @ Matrix.Rotation(math.radians(rx_deg), 3, "X")
            @ Matrix.Rotation(math.radians(ry_deg), 3, "Y")
        )
        mr = rest_mats[pbone.name]
        pbone.rotation_mode = "XYZ"
        pbone.rotation_euler = (mr.inverted() @ rw @ mr).to_euler("XYZ")

    drop_deg = 58.0 if is_tpose else 8.0
    arm_obj.animation_data_create()
    pb = arm_obj.pose.bones

    def reset_pose():
        for bname, pbone in pb.items():
            pbone.location = (0, 0, 0)
            pbone.rotation_mode = "XYZ"
            pbone.rotation_euler = (0, 0, 0)
        set_world_rot(pb["UpperArm.L"], 0, -drop_deg, 0)
        set_world_rot(pb["UpperArm.R"], 0, drop_deg, 0)

    clips = []

    # 1. Idle (gentle breathing & relaxed arms)
    def anim_idle():
        for f, ang in ((1, 0.0), (20, 2.2), (41, 0.0)):
            reset_pose()
            set_world_rot(pb["Spine"], -ang, 0, 0)
            for pbone in pb.values():
                pbone.keyframe_insert("rotation_euler", frame=f)

    # 2. Walk
    def anim_walk():
        for f, ph in ((1, 0.0), (7, 1.0), (13, 0.0), (19, -1.0), (25, 0.0)):
            reset_pose()
            set_world_rot(pb["Spine"], -6.0, 0, ph * 4.0)
            set_world_rot(pb["UpperLeg.L"], -ph * 28.0, 0, 0)
            set_world_rot(pb["UpperLeg.R"], ph * 28.0, 0, 0)
            set_world_rot(pb["LowerLeg.L"], max(0.0, -ph * 28.0) + 6.0, 0, 0)
            set_world_rot(pb["LowerLeg.R"], max(0.0, ph * 28.0) + 6.0, 0, 0)
            set_world_rot(pb["UpperArm.L"], ph * 22.0, -drop_deg, 0)
            set_world_rot(pb["UpperArm.R"], -ph * 22.0, drop_deg, 0)
            for pbone in pb.values():
                pbone.keyframe_insert("rotation_euler", frame=f)

    # 3. Run
    def anim_run():
        for f, ph in ((1, 0.0), (5, 1.0), (9, 0.0), (13, -1.0), (17, 0.0)):
            reset_pose()
            set_world_rot(pb["Spine"], -12.0, 0, ph * 7.0)
            set_world_rot(pb["UpperLeg.L"], -ph * 48.0, 0, 0)
            set_world_rot(pb["UpperLeg.R"], ph * 48.0, 0, 0)
            set_world_rot(pb["LowerLeg.L"], max(0.0, -ph * 52.0) + 12.0, 0, 0)
            set_world_rot(pb["LowerLeg.R"], max(0.0, ph * 52.0) + 12.0, 0, 0)
            set_world_rot(pb["UpperArm.L"], ph * 40.0, -drop_deg, 0)
            set_world_rot(pb["UpperArm.R"], -ph * 40.0, drop_deg, 0)
            set_world_rot(pb["ForeArm.L"], -28.0, 0, 0)
            set_world_rot(pb["ForeArm.R"], -28.0, 0, 0)
            for pbone in pb.values():
                pbone.keyframe_insert("rotation_euler", frame=f)

    # 4. Jump
    def anim_jump():
        for f in (1, 15):
            reset_pose()
            set_world_rot(pb["Spine"], -10.0, 0, 0)
            set_world_rot(pb["UpperLeg.L"], -45.0, 0, 0)
            set_world_rot(pb["LowerLeg.L"], 60.0, 0, 0)
            set_world_rot(pb["UpperLeg.R"], -20.0, 0, 0)
            set_world_rot(pb["LowerLeg.R"], 32.0, 0, 0)
            set_world_rot(pb["UpperArm.L"], -45.0, -(drop_deg * 0.4), 0)
            set_world_rot(pb["UpperArm.R"], -45.0, drop_deg * 0.4, 0)
            for pbone in pb.values():
                pbone.keyframe_insert("rotation_euler", frame=f)

    # 5. Drive (Seated Pose)
    def anim_drive():
        for f in (1, 10):
            reset_pose()
            set_world_rot(pb["Spine"], -5.0, 0, 0)
            set_world_rot(pb["UpperLeg.L"], -80.0, 0, 0)
            set_world_rot(pb["LowerLeg.L"], 80.0, 0, 0)
            set_world_rot(pb["UpperLeg.R"], -80.0, 0, 0)
            set_world_rot(pb["LowerLeg.R"], 80.0, 0, 0)
            set_world_rot(pb["UpperArm.L"], -55.0, -(drop_deg * 0.6), 0)
            set_world_rot(pb["UpperArm.R"], -55.0, drop_deg * 0.6, 0)
            for pbone in pb.values():
                pbone.keyframe_insert("rotation_euler", frame=f)

    # 6. Aim (Right arm extended straight ahead holding gun!)
    def anim_aim():
        for f in (1, 10):
            reset_pose()
            set_world_rot(pb["UpperArm.R"], -86.0, drop_deg * 0.9, 0)
            set_world_rot(pb["ForeArm.R"], -8.0, 0, 0)
            set_world_rot(pb["UpperArm.L"], -35.0, -drop_deg, 0)
            for pbone in pb.values():
                pbone.keyframe_insert("rotation_euler", frame=f)

    clips = [
        ("Idle", anim_idle),
        ("Walk", anim_walk),
        ("Run", anim_run),
        ("Jump", anim_jump),
        ("Drive", anim_drive),
        ("Aim", anim_aim),
    ]

    for cname, fn in clips:
        act = bpy.data.actions.new(name=cname)
        act.use_fake_user = True
        arm_obj.animation_data.action = act
        fn()
    arm_obj.animation_data.action = bpy.data.actions.get("Idle")
    reset_pose()


def optimize_images_highres(max_tex):
    try:
        bpy.ops.outliner.orphans_purge(do_recursive=True)
    except Exception:
        pass
    tmp_dir = tempfile.mkdtemp(prefix="glbt4k_")
    for idx, img in enumerate(list(bpy.data.images)):
        if img.name in ("Render Result", "Viewer Node") or img.source == "GENERATED":
            continue
        ext_low = (img.filepath or "").lower()
        if ext_low.endswith((".exr", ".hdr")):
            bpy.data.images.remove(img, do_unlink=True)
            continue
        try:
            w, h = img.size[0], img.size[1]
            if w <= 0 or h <= 0:
                bpy.data.images.remove(img, do_unlink=True)
                continue
            if max(w, h) > max_tex:
                ratio = float(max_tex) / float(max(w, h))
                nw = max(64, int(round(w * ratio)))
                nh = max(64, int(round(h * ratio)))
                img.scale(nw, nh)
                # Re-save resized image cleanly
                out_img = os.path.join(tmp_dir, f"{idx}_{img.name[:24]}.png")
                img.filepath_raw = out_img
                img.file_format = "PNG"
                img.save()
                if img.packed_file:
                    img.unpack(method="REMOVE")
                img.filepath = out_img
                img.reload()
            img.pack()
        except Exception as exc:
            print(f"[warn] img {img.name}: {exc}")


def export_glb(out_path):
    props = {p.identifier for p in bpy.ops.export_scene.gltf.get_rna_type().properties}
    kw = {
        "filepath": out_path,
        "export_format": "GLB",
        "use_visible": True,
        "export_cameras": False,
        "export_lights": False,
        "export_texcoords": True,
        "export_normals": True,
        "export_materials": "EXPORT",
        "export_image_format": "AUTO",
        "export_jpeg_quality": 92,
        "export_animations": True,
        "export_apply": False,
        "export_draco_mesh_compression_enable": False,
    }
    if "export_animation_mode" in props:
        kw["export_animation_mode"] = "ACTIONS"
    bpy.ops.export_scene.gltf(**kw)


def main():
    args = parse_args()
    in_path = os.path.abspath(args.input)
    out_path = os.path.abspath(args.out)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)

    ext = os.path.splitext(in_path)[1].lower()
    if ext == ".blend":
        bpy.ops.wm.open_mainfile(filepath=in_path)
    else:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        if ext == ".fbx":
            bpy.ops.import_scene.fbx(filepath=in_path, automatic_bone_orientation=True)
        elif ext == ".obj":
            bpy.ops.wm.obj_import(filepath=in_path)
        elif ext in (".glb", ".gltf"):
            bpy.ops.import_scene.gltf(filepath=in_path)
        else:
            raise ValueError(f"Unsupported format {ext}")

    strip_world_hdri()
    sdirs = [os.path.dirname(in_path)]
    if args.tex_dir:
        sdirs.insert(0, os.path.abspath(args.tex_dir))
    resolve_missing_textures(sdirs)

    clean_scene(args.kind)
    decimate_scene(args.max_tris, args.kind)
    normalize_world_bounds(args.kind, in_path)
    style_materials(args.kind, in_path, args.tex_dir, args.bake_res)

    if args.kind == "hero":
        build_rig_and_6_animations()

    optimize_images_highres(args.max_tex)
    export_glb(out_path)
    print(f"[done] 4K Native Exported {out_path} ({os.path.getsize(out_path)/(1024*1024):.2f} MB)")


if __name__ == "__main__":
    main()
