# Rendu de l'intro pour le jeu, SANS le logo (le titre est affiché par le jeu). Ne modifie pas le .blend.
# Usage : blender --background Tilleuls_Entree.blend --python tools/blender/render_intro_video.py -- sortie.mp4
import bpy, sys
out = sys.argv[sys.argv.index("--") + 1]
sc = bpy.context.scene
logo = bpy.data.objects.get("Logo_Title")
if logo:
    logo.hide_render = True
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = 1280, 720, 100
sc.render.image_settings.media_type = "VIDEO" if hasattr(sc.render.image_settings, "media_type") else sc.render.image_settings.file_format
sc.render.image_settings.file_format = "FFMPEG"
sc.render.ffmpeg.format = "MPEG4"
sc.render.ffmpeg.codec = "H264"
sc.render.ffmpeg.constant_rate_factor = "HIGH"
sc.render.ffmpeg.ffmpeg_preset = "GOOD"
sc.render.ffmpeg.audio_codec = "NONE"
sc.render.filepath = out
print("RENDU", sc.frame_start, "→", sc.frame_end, "vers", out)
bpy.ops.render.render(animation=True)
print("FINI", out)
