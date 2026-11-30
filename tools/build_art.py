# /// script
# requires-python = "==3.13.*"
# dependencies = ["bpy==5.2.*"]
# ///
"""Blender as a library: build the kit, art/dragon_kit.glb and art/dragon_kit.blend.

deno task art      uses Blender 5.2 (the header above)
deno task art:lts  uses Blender 4.5 LTS, for Intel Macs, which Blender 5 dropped
deno task blender  opens art/dragon_kit.blend in the Blender app, to look around

Every piece fills one 1x1 grid cell and is made by a builder function listed in
PIECES (the dragon) or TILES (the ground). The starter's builders all use voxels(),
but a builder can make any geometry: swap one out and the game picks it up by name.

Conventions the game relies on (Blender coordinates, Z up):
  - A cell spans x and y from -0.5 to 0.5. +Y is the direction of travel.
  - Openings must match Kit.OPENINGS in core/kit.gd: the head and tail join the
    body at the back and front, the turn joins the back and the right side.
  - Floors lie with their top at z = 0; everything else stands on z = 0.

Editing by hand in Blender instead:
  The game loads only art/dragon_kit.glb, never the .blend. After editing a .blend in
  Blender, export it yourself with File > Export > glTF 2.0 (.glb/.gltf):
    Format: glTF Binary (.glb)        File: art/dragon_kit.glb
    Include: no Limit to boxes ticked; Cameras and Punctual Lights unticked
    Transform: +Y Up ticked           Mesh: Apply Modifiers ticked
  and keep the object names (head, straight, turn, tail, floor, wall, ...).
  WARNING: deno task art rewrites BOTH art/dragon_kit.blend and art/dragon_kit.glb,
  erasing hand edits. Before editing, File > Save As a copy such as art/my_kit.blend
  (deno task blender art/my_kit.blend reopens it). The tradeoff: from then on the
  kit lives in that file, not in this script, so a change here no longer reaches it
  unless you redo it by hand, and a .blend is hard to review in a diff.
"""

from pathlib import Path

import bpy  # first: importing bpy is what makes bmesh and mathutils available
import bmesh
from mathutils import Matrix

# Paths from this file, not the current directory, so the script works from anywhere.
# Build them with pathlib rather than gluing strings together, as Blender's gotchas advise:
# https://docs.blender.org/api/current/info_gotchas_file_paths_and_encoding.html
ART = Path(__file__).resolve().parent.parent / "art"
GLB = ART / "dragon_kit.glb"
BLEND = ART / "dragon_kit.blend"

VOXELS = 8  # voxels per cell edge

MATERIALS = []  # every material, in order; a face's material_index points into this list
PALETTE = {}  # voxel character -> index in MATERIALS; filled in by make_materials()


def reset_scene():
    """Start from an empty file, so nothing from Blender's default scene (cube, camera,
    light) or an earlier run leaks into the kit."""
    bpy.ops.wm.read_factory_settings(use_empty=True)


# --- Materials ------------------------------------------------------------------


def pbr_material(name, color, metallic=0.0, roughness=0.5, emission=None, strength=1.0):
    """A Principled BSDF using only inputs glTF keeps. Returns its index in MATERIALS.
    Emission above about 1 blooms in the game, because the stage has glow switched on."""
    material = bpy.data.materials.new(name)
    if bpy.app.version < (5, 0):  # 4.x starts without nodes; 5.x always has them and deprecates use_nodes
        material.use_nodes = True
    # Find the node by type, not by its name, which a non-English Blender may translate:
    # https://terminalskills.io/skills/blender-scripting (section 9, Assign materials)
    bsdf = next(node for node in material.node_tree.nodes if node.type == 'BSDF_PRINCIPLED')
    bsdf.inputs["Base Color"].default_value = srgb(color)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission:  # glTF keeps a color up to 1 plus a strength (KHR_materials_emissive_strength)
        bsdf.inputs["Emission Color"].default_value = srgb(emission)
        bsdf.inputs["Emission Strength"].default_value = strength
    material.diffuse_color = srgb(color)  # the viewport's solid color, for the GUI
    MATERIALS.append(material)
    return len(MATERIALS) - 1


def srgb(hex_code):
    """A hex color as Blender wants it: linear RGBA."""
    channels = [int(hex_code.lstrip("#")[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels) + (1.0,)


def make_materials():
    """One material per voxel character. Runs after reset_scene(), which would erase them."""
    PALETTE.update({
        "#": pbr_material("Scales", "#2c86ba", metallic=0.12, roughness=0.45),
        "*": pbr_material("Mane", "#232226", metallic=0.0, roughness=0.78),
        "h": pbr_material("Horns", "#cf9d5c", metallic=0.05, roughness=0.62),
        "e": pbr_material("Eye", "#ffe033", emission="#ffd000", strength=5.5),
        "o": pbr_material("Ember", "#ff8b1f", emission="#ffb703", strength=3.0),
        "s": pbr_material("SkyMote", "#1a2647", roughness=0.9),
        "t": pbr_material("SkyStar", "#fff6d1", emission="#fff6d1", strength=2.2, roughness=0.8),
        "w": pbr_material("FlameCloudBase", "#c44512", emission="#9e2f08", strength=0.65, roughness=0.88),
        "v": pbr_material("FlameCloudMid", "#ff7714", emission="#ff6a10", strength=1.15, roughness=0.82),
        "u": pbr_material("FlameCloudTip", "#ffb703", emission="#ffb703", strength=1.8, roughness=0.75),
        "b": pbr_material("Glass", "#3B1e0d", roughness=0.15, metallic=0.05),
        "d": pbr_material("Whiskey", "#c96a16", emission="#b85810", roughness=0.2, strength=1.4),
        "c": pbr_material("Cork", "#b88958", metallic=0.0, roughness=0.92),
    })


# --- Builders: each adds one piece's geometry to a bmesh ------------------------------
# bmesh builds meshes from data alone, with no edit mode or selection involved; Blender
# calls it the best way to create and edit faces:
# https://docs.blender.org/api/current/info_gotchas_meshes.html


def voxels(bm, layers, below_ground=0):
    """Add one cube per palette character. Each layer is a top-down view of the cell,
    from the ground up: the top row is the front (+Y), the bottom row is the back."""
    for z, layer in enumerate(layers):
        for row, line in enumerate(layer.split()):
            for column, char in enumerate(line):
                if char not in PALETTE:
                    continue
                center = (
                    (column + 0.5) / VOXELS - 0.5,
                    0.5 - (row + 0.5) / VOXELS,
                    (z - below_ground + 0.5) / VOXELS,
                )
                cube = bmesh.ops.create_cube(bm, size=1 / VOXELS, matrix=Matrix.Translation(center))
                for face in {f for v in cube["verts"] for f in v.link_faces}:
                    face.material_index = PALETTE[char]

def build_bottle(bm):
    """Corked whiskey bottle with glowing amber whiskey in an 8x8 voxel cell."""
    body = """
        ........
        ..bbbb..
        .bddddb.
        .bddddb.
        .bddddb.
        .bddddb.
        ..bbbb..
        ........
        """
    voxels(bm, [body, body, body, """
        ........
        ........
        ..bbbb..
        .bddddb.
        .bddddb.
        ..bbbb..
        ........
        ........
        """, """
        ........
        ........
        ........
        ...bb...
        ...bb...
        ........
        ........
        ........
        """, """
        ........
        ........
        ........
        ...cc...
        ...cc...
        ........
        ........
        ........
        """])


def build_head(bm):
    """Kaido dragon head (8x8): snout, whiskers, glowing eyes, mane, and curved horns."""
    voxels(bm, ["""
        ...##...
        ..####..
        *######*
        *######*
        .######.
        .h####h.
        .h####h.
        .h####h.
        """, """
        ...##...
        ..####..
        .e####e.
        *.####.*
        ..####..
        ..####..
        ..####..
        ..####..
        """, """
        ........
        ...##...
        ..####..
        .h****h.
        h.****.h
        ..****..
        ...**...
        ...**...
        """, """
        ........
        ........
        ........
        ........
        h..**..h
        h..**..h
        .h.**.h.
        ........
        """, """
        ........
        ........
        ........
        ........
        ........
        .h....h.
        ..h..h..
        ........
        """])


def build_straight(bm):
    """Kaido body segment (8x8) with golden-tan belly edges and spiky dark dorsal mane."""
    voxels(bm, ["""
        .h####h.
        .h####h.
        .h####h.
        .h####h.
        .h####h.
        .h####h.
        .h####h.
        .h####h.
        """, """
        ..####..
        ..####..
        .*####*.
        ..####..
        ..####..
        .*####*.
        ..####..
        ..####..
        """, """
        ...**...
        ..****..
        ...**...
        ...**...
        ..****..
        ...**...
        ...**...
        ...**...
        """, """
        ........
        ...**...
        ........
        ........
        ...**...
        ........
        ...*....
        ........
        """])


def build_turn(bm):
    """Curved 8x8 corner piece matching Kit.OPENINGS (back -Y to right +X) seamlessly."""
    voxels(bm, ["""
        ........
        ...hhhhh
        ..hh####
        .hh#####
        .h######
        .h######
        .h####hh
        .h####h.
        """, """
        ........
        ........
        ....####
        ...#####
        ..######
        ..######
        ..####..
        ..####..
        """, """
        ........
        ........
        ........
        ....****
        ...*****
        ...**...
        ...**...
        ...**...
        """, """
        ........
        ........
        ........
        .....*..
        ...**...
        ...*....
        ........
        ........
        """])


def build_tail(bm):
    """Tapering 8x8 Kaido tail ending in a dark mane tuft and glowing ember flame."""
    voxels(bm, ["""
        .h####h.
        .h####h.
        ..####..
        ..####..
        ...##...
        ...**...
        ..*oo*..
        ...oo...
        """, """
        ..####..
        ..####..
        ...##...
        ...##...
        ...**...
        ...**...
        ...oo...
        ........
        """, """
        ...**...
        ...**...
        ...**...
        ....*...
        ........
        ........
        ........
        ........
        """])


def build_floor(bm):
    """Minimal sky-mote marker for the kit catalog; Stage renders open starry sky instead."""
    voxels(bm, ["""
        ........
        ........
        ...s....
        ........
        ....t...
        ........
        ........
        ........
        """], below_ground=1)


def build_wall(bm):
    """Swirling 8x8 orange-gold Kaido flame clouds framing the night-sky arena."""
    voxels(bm, ["""
        ..wwww..
        .wwwwww.
        wwwwwwww
        wwwwwwww
        wwwwwwww
        wwwwwwww
        .wwwwww.
        ..wwww..
        """, """
        ...vv...
        .wvvvvv.
        wvvvvvvw
        vvvvvvvv
        wvvvvvvw
        .vvvvvv.
        ..wwww..
        ........
        """, """
        ........
        ..vvvv..
        .vuuuuv.
        .vuuuuv.
        ..vvvv..
        ...vv...
        ........
        ........
        """, """
        ........
        ........
        ...uu...
        ..uuu...
        ...u....
        ........
        ........
        ........
        """])


PIECES = {  # the dragon kit; the game finds each mesh by these names
    "head": build_head,
    "straight": build_straight,
    "turn": build_turn,
    "tail": build_tail,
    "bottle": build_bottle
}
TILES = {  # one entry per kind in core/board.gd's TILES; a new kind is one builder and one line
    "floor": build_floor,
    "wall": build_wall,
}


# --- Objects and layout ---------------------------------------------------------


def make_object(scene, name, build, location=(0, 0, 0)):
    """Run a builder on a fresh bmesh and turn the result into a mesh object called name.
    The game uses only the mesh; location just spreads the kit out for model viewers."""
    bm = bmesh.new()
    build(bm)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    # Keep only the materials this object uses, renumbering faces to match.
    used = sorted({p.material_index for p in mesh.polygons})
    mesh.polygons.foreach_set("material_index", [used.index(p.material_index) for p in mesh.polygons])
    for index in used:
        mesh.materials.append(MATERIALS[index])
    # bpy.data creates the object directly; bpy.ops.mesh.primitive_*_add would depend on
    # the active object and selection, which an operator reads from the context:
    # https://docs.blender.org/api/current/info_gotchas_operators.html
    obj = bpy.data.objects.new(name, mesh)
    # Blender quietly changes a name that is too long or already taken, and the game
    # finds pieces by name, so fail loudly instead:
    # https://docs.blender.org/api/current/info_gotchas_internal_data_and_python_objects.html
    if obj.name != name:
        raise ValueError(f"Blender renamed {name!r} to {obj.name!r}; pick a shorter, unique name")
    obj.location = location
    scene.collection.objects.link(obj)


def lay_out_kit(scene):
    """One row per registry, so a GLB viewer shows a tidy catalog instead of every piece
    stacked on the origin. Each mesh is still modeled around its own cell's center."""
    spacing = 1.5
    for row, registry in enumerate([PIECES, TILES]):
        for column, (name, build) in enumerate(registry.items()):
            make_object(scene, name, build, location=(column * spacing, -row * spacing, 0))


# --- Export ---------------------------------------------------------------------


def export():
    """Write the .glb the game loads, then the .blend for the Blender app.
    glTF export has no data API, only an operator, so every option that could depend
    on what is selected or active is spelled out. These match the steps in the docstring.
    Enum values such as 'GLB' get single quotes, Blender's own style:
    https://docs.blender.org/api/current/info_best_practice.html"""
    bpy.ops.export_scene.gltf(
        filepath=str(GLB),
        export_format='GLB',
        use_selection=False,
        export_apply=True,
        export_cameras=False,
        export_lights=False,
    )
    # No art/dragon_kit.blend1 backup: the script is the backup, and the next run rewrites this.
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND))


def main():
    reset_scene()
    make_materials()
    lay_out_kit(bpy.context.scene)
    export()
    print(f"Built {GLB.name} and {BLEND.name} with Blender {bpy.app.version_string}")


# Run only as a script, not when another file imports this one for its builders:
# https://docs.python.org/3/library/__main__.html
if __name__ == "__main__":
    main()
