# Export FBX commun vers Roblox Studio (utilisé par tous les export_*.py).
# Tout se fait en mémoire : le .blend n'est jamais enregistré.
#
# Règles appliquées (voir docs/context/IMPORT_BLENDER_ROBLOX.md) :
#   • unités en mètres (dans l'importateur 3D de Studio : unité d'échelle = Mètre → 1 m = 3,571 studs) ;
#   • textures INTÉGRÉES au FBX ; l'exporteur FBX de Blender ne lit que les textures branchées sur un
#     Principled BSDF : un matériau qui passe sa texture par une Emission (nos palettes) n'en exporte aucune.
#     prepare_materials() ajoute donc, en mémoire, un Principled BSDF qui reprend la texture en Base Color ;
#   • contrôles avant export : ≤ 20 000 triangles par objet (limite Roblox, sinon l'import échoue),
#     1 matière par objet (Roblox n'en garde qu'une), échelle non appliquée, objets quasi nuls (effets).
import bpy

MAX_TRIS = 20000
TINY = 0.05  # en dessous, un objet arrive minuscule : c'est un effet à refaire dans Roblox

FBX_SETTINGS = dict(
    use_selection=True,
    object_types={"MESH"},
    apply_unit_scale=True,
    apply_scale_options="FBX_SCALE_UNITS",
    axis_forward="-Z",
    axis_up="Y",
    mesh_smooth_type="FACE",
    path_mode="COPY",
    embed_textures=True,
    bake_anim=False,
)


def _surface_node(mat):
    out = next((n for n in mat.node_tree.nodes if n.type == "OUTPUT_MATERIAL" and n.is_active_output), None)
    if out is None or not out.inputs["Surface"].links:
        return out, None
    return out, out.inputs["Surface"].links[0].from_node


def prepare_materials(objs):
    """Branche chaque texture sur un Principled BSDF pour que l'exporteur FBX l'écrive."""
    fixed = []
    mats = {s.material for ob in objs for s in ob.material_slots if s.material and s.material.use_nodes}
    for mat in mats:
        out, surface = _surface_node(mat)
        if out is None or (surface is not None and surface.type == "BSDF_PRINCIPLED"):
            continue
        image = next((n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE" and n.image), None)
        if image is None:
            continue
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        bsdf = nodes.new("ShaderNodeBsdfPrincipled")
        links.new(image.outputs["Color"], bsdf.inputs["Base Color"])
        links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
        if not image.image.packed_file:
            image.image.pack()
        fixed.append(mat.name)
    if fixed:
        print("FBX textures branchées sur Principled BSDF :", ", ".join(sorted(fixed)))


def _tris(ob, depsgraph):
    ev = ob.evaluated_get(depsgraph)
    mesh = ev.to_mesh()
    mesh.calc_loop_triangles()
    count = len(mesh.loop_triangles)
    ev.to_mesh_clear()
    return count


def check(objs):
    """Contrôles Roblox. Renvoie la liste des objets trop lourds (l'export est refusé s'il y en a)."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    heavy, multi, unscaled, tiny = [], [], [], []
    total = 0
    for ob in objs:
        tris = _tris(ob, depsgraph)
        total += tris
        if tris > MAX_TRIS:
            heavy.append(f"{ob.name} ({tris})")
        if len([s for s in ob.material_slots if s.material]) > 1:
            multi.append(ob.name)
        scale = ob.matrix_world.to_scale()
        if min(abs(scale.x), abs(scale.y), abs(scale.z)) < TINY:
            tiny.append(ob.name)
        elif any(abs(v - 1) > 1e-3 for v in ob.scale):
            unscaled.append(ob.name)
    print(f"FBX contrôle : {len(objs)} objets, {total} triangles au total")
    if multi:
        print("  ATTENTION plusieurs matières (Roblox n'en garde qu'une) :", ", ".join(multi[:15]))
    if unscaled:
        print("  info échelle non appliquée (normal si animé) :", ", ".join(unscaled[:15]))
    if tiny:
        print("  ATTENTION objets quasi nuls (effets à recréer dans Roblox, pas à importer) :", ", ".join(tiny[:15]))
    if heavy:
        print(f"  ERREUR plus de {MAX_TRIS} triangles (Decimate ou découpe nécessaire) :", ", ".join(heavy))
    return heavy


def export(objs, path):
    """Sélectionne objs, contrôle, corrige les matériaux et écrit le FBX."""
    objs = [ob for ob in objs if ob.type == "MESH"]
    heavy = check(objs)
    if heavy:
        raise SystemExit(f"Export annulé : {len(heavy)} objet(s) au-dessus de {MAX_TRIS} triangles")
    prepare_materials(objs)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objs:
        ob.hide_set(False)
        ob.hide_viewport = False
        ob.select_set(True)
    bpy.ops.export_scene.fbx(filepath=path, **FBX_SETTINGS)
    print("FBX écrit :", path)
