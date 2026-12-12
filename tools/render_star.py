"""Bake the spinning reward star with Blender 5.

    blender --background --factory-startup --python tools/render_star.py

One orthographic Cycles shot holds all 32 angles, in reading order.
The shared studio environment keeps highlights stationary while the metal turns.
"""
import math
from pathlib import Path

import bpy
from mathutils import Vector

OUTPUT = Path(__file__).resolve().parents[1] / "assets/art/star.png"
COLS, ROWS, SIZE = 8, 4, 192
PITCH = 2.11


def metal(name, gold, glow, roughness=0.19):
    material = bpy.data.materials.new(name)
    bsdf = material.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*gold, 1)
    bsdf.inputs["Metallic"].default_value = 0.88
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Coat Weight"].default_value = 0.12
    bsdf.inputs["Coat Roughness"].default_value = 0.17
    bsdf.inputs["Emission Color"].default_value = (*gold, 1)
    bsdf.inputs["Emission Strength"].default_value = glow
    return material


def studio(scene):
    # Slanted strip lights, reflected in every angle of the object.
    world = bpy.data.worlds.new("Sunlit atelier")
    scene.world = world
    world.cycles.sampling_method = 'NONE'
    nodes, links = world.node_tree.nodes, world.node_tree.links
    coords = nodes.new("ShaderNodeTexCoord")
    slope = nodes.new("ShaderNodeVectorMath")
    slope.operation = 'DOT_PRODUCT'
    slope.inputs[1].default_value = Vector((-0.55, 1, 0.1)).normalized() * 0.5
    links.new(coords.outputs["Generated"], slope.inputs[0])
    offset = nodes.new("ShaderNodeMath")
    offset.operation = 'ADD'
    offset.inputs[1].default_value = 0.5
    links.new(slope.outputs["Value"], offset.inputs[0])
    strips = nodes.new("ShaderNodeValToRGB")
    links.new(offset.outputs[0], strips.inputs[0])
    ramp = strips.color_ramp.elements
    ramp.remove(ramp[1])
    for position, intensity in [
        (0.0, 0.21), (0.07, 1.85), (0.19, 0.08), (0.27, 0.32),
        (0.31, 2.15), (0.36, 0.48), (0.49, 0.18), (0.54, 1.25),
        (0.69, 1.48), (0.77, 0.38), (0.82, 5.1), (0.91, 2.6), (1.0, 0.26),
    ]:
        element = ramp.new(position) if position else ramp[0]
        element.color = (intensity, intensity, intensity, 1.0)
    links.new(strips.outputs["Color"], nodes["Background"].inputs["Color"])


def silhouette():
    # Each point and each inside corner gets its own round-over.
    vertices = []
    for i in range(10):
        angle = math.pi / 2 + math.pi * i / 5
        radius = 0.547 if i % 2 else 1.1
        vertices.append(Vector((math.cos(angle), math.sin(angle))) * radius)
    outline = []
    for i, v in enumerate(vertices):
        cut = 0.16 if i % 2 else 0.31
        a = v.lerp(vertices[i - 1], cut)
        b = v.lerp(vertices[(i + 1) % 10], cut)
        for j in range(9):
            t = j / 8
            outline.append(a * (1-t)**2 + v * (2*t*(1-t)) + b * t**2)
    return outline


def star_mesh():
    outline = silhouette()
    n = len(outline)
    vertices, faces, styles = [], [], []
    # Rolled polished rim, recessed amber groove, and high, faceted face.
    profile = [
        (0.995, 0.000, 2), (1.000, 0.014, 2), (1.000, 0.071, 0),
        (0.993, 0.109, 0), (0.975, 0.139, 1), (0.941, 0.160, 1),
        (0.906, 0.166, 1), (0.876, 0.160, 0), (0.854, 0.138, 2),
        (0.834, 0.161, 2), (0.814, 0.192, 1), (0.795, 0.200, 3),
    ]
    for side in (1, -1):
        base = len(vertices)
        for j, (scale, depth, material) in enumerate(profile):
            vertices.extend((v.x * scale, v.y * scale - 0.089, depth * side) for v in outline)
            if not j:
                continue
            for i in range(n):
                a, b = base + (j-1)*n + i, base + (j-1)*n + (i+1) % n
                faces.append((a, b, b+n, a+n)[::side])
                styles.append((material, True))
        apex = len(vertices)
        vertices.append((0, -0.089, side * 0.398))
        for i in range(n):
            faces.append((apex-n+i, apex-n+(i+1) % n, apex)[::side])
            styles.append((3, False))
    mesh = bpy.data.meshes.new("Five rays")
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(metal("Gold", (0.91, 0.28, 0.012), 0.11))
    mesh.materials.append(metal("Burnished edge", (1.0, 0.55, 0.11), 0.12, 0.13))
    mesh.materials.append(metal("Amber", (0.54, 0.11, 0.01), 0.09, 0.26))
    mesh.materials.append(metal("Electrum", (1.0, 0.42, 0.009), 0.24, 0.20))
    for poly, (index, smooth) in zip(mesh.polygons, styles):
        poly.material_index = index
        poly.use_smooth = smooth
    return mesh


def render():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 512
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 2
    scene.view_settings.view_transform = 'Standard'
    scene.render.film_transparent = True
    scene.render.resolution_x = COLS * SIZE
    scene.render.resolution_y = ROWS * SIZE
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.filepath = str(OUTPUT)
    studio(scene)
    bpy.ops.object.camera_add(location=(0, 0, 12))
    scene.camera = bpy.context.object
    scene.camera.data.type = 'ORTHO'
    scene.camera.data.ortho_scale = COLS * PITCH
    mesh = star_mesh()
    for i in range(COLS * ROWS):
        star = bpy.data.objects.new(f"Star {i:02}", mesh)
        scene.collection.objects.link(star)
        x, y = i % COLS - (COLS - 1) / 2, (ROWS - 1) / 2 - i // COLS
        star.location = (x * PITCH, y * PITCH, 0)
        star.rotation_euler.y = i * math.tau / (COLS * ROWS)
        # The camera sees a sheet. Each star only sees the studio.
        star.visible_glossy = False
        star.visible_diffuse = False
        star.visible_shadow = False
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    render()
