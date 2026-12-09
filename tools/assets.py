"""Generate the enclosure meshes, palette textures, inventory renders and item scripts."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[1] / "42.22"
media = root / "media"
tiers = [128, 256, 512, 1024, 4096, 16384, 65536]
accents = ["#80beca", "#92c9a4", "#dcbd73", "#ea945d", "#b296d5", "#5cbdeb", "#ef797c"]
scripts = ["module CJSDigital\n{\n    imports { Base }"]
names = {}
recipes = {}
renders = []

def enclosure(cx, cy, cz, w, h, d, bevel, color):
    ring = [(-w/2+bevel,-d/2),(w/2-bevel,-d/2),(w/2,-d/2+bevel),
            (w/2,d/2-bevel),(w/2-bevel,d/2),(-w/2+bevel,d/2),
            (-w/2,d/2-bevel),(-w/2,-d/2+bevel)]
    low, high = [[(cx+x,cy+y,cz+z) for x,z in ring] for y in (-h/2,h/2)]
    faces = [(list(reversed(high)),color),(low,color)]
    for i in range(8):
        j=(i+1)%8
        faces.append(([low[i],high[i],high[j],low[j]],color))
    return faces

def export(name, faces, accent):
    palette = ["#242c32","#48535d","#141c20","#a2acaf",accent,"#396277"]
    tex = Image.new("RGB",(128,16))
    draw = ImageDraw.Draw(tex)
    for i,c in enumerate(palette):
        draw.rectangle((16*i,0,16*i+15,15),fill=c)
    tex.save(media/"textures"/(name+".png"))
    vertices, uv, polys = [], [], []
    for face,color in faces:
        start=len(vertices)
        vertices.extend(face)
        uv.extend([((color+.5)/8,.5)]*len(face))
        for i in range(1,len(face)-1):
            polys.append((start,start+i,start+i+1))
    def array(rows):
        return str(len(rows))+";\n"+",\n".join(rows)+";\n"
    mesh = "xof 0303txt 0032\nMesh "+name+" {\n"
    mesh += array(["%.6f;%.6f;%.6f;"%v for v in vertices])
    mesh += array(["3;%d,%d,%d;"%p for p in polys])
    mesh += "MeshTextureCoords {\n"+array(["%.6f;%.6f;"%v for v in uv])+"}\n}\n"
    (media/"models_X"/(name+".x")).write_text(mesh)
    def project(v):
        x,y,z=v
        return (x*.82-z*.57, -y*.88+(x*.57+z*.82)*.47)
    points=[project(v) for v in vertices]
    xmin,xmax=min(x for x,y in points),max(x for x,y in points)
    ymin,ymax=min(y for x,y in points),max(y for x,y in points)
    scale=400/max(xmax-xmin,ymax-ymin)
    img=Image.new("RGBA",(448,448))
    pixels = np.array(img)
    depth = np.full((448,448), -np.inf)
    for face,color in faces:
        coords = [(224+(x-(xmin+xmax)/2)*scale,224+(y-(ymin+ymax)/2)*scale) for x,y in map(project,face)]
        distances = [x*.57*.88+y*.47+z*.82*.88 for x,y,z in face]
        for j in range(1,len(face)-1):
            (ax,ay),(bx,by),(cx,cy) = coords[0],coords[j],coords[j+1]
            det = (by-cy)*(ax-cx)+(cx-bx)*(ay-cy)
            if abs(det)<1e-8: continue
            x0,x1 = int(min(ax,bx,cx)),int(max(ax,bx,cx))+1
            y0,y1 = int(min(ay,by,cy)),int(max(ay,by,cy))+1
            yy,xx = np.mgrid[y0:y1,x0:x1]+0.5
            u = ((by-cy)*(xx-cx)+(cx-bx)*(yy-cy))/det
            v = ((cy-ay)*(xx-cx)+(ax-cx)*(yy-cy))/det
            z = u*distances[0]+v*distances[j]+(1-u-v)*distances[j+1]
            target = depth[y0:y1,x0:x1]
            visible = (u>=0)&(v>=0)&(u+v<=1)&(z>=target)
            target[visible] = z[visible]
            rgb = bytes.fromhex(palette[color][1:])
            pixels[y0:y1,x0:x1][visible] = [*rgb,255]
    img = Image.fromarray(pixels)
    img.resize((64,64),Image.Resampling.LANCZOS).save(media/"textures"/("Item_"+name+".png"))
    return img

for i,tier in enumerate(tiers+[0]):
    name = "Disk"+str(tier) if tier else "Drive"
    model = "CJSDS"+name
    label = ("Storage Disk "+(str(tier//1024)+"K" if tier>=1024 else str(tier))) if tier else "Disk Drive Terminal"
    names["CJSDigital."+name]=label
    faces=[]
    def part(x,y,z,w,h,d,b,c):
        faces.extend(enclosure(x,y,z,w,h,d,b,c))
    if tier:
        part(0,.009,0,.12,.018,.081,.009,0)
        part(0,.020,-.004,.113,.006,.067,.008,1)
        part(-.033,.024,0,.012,.002,.052,.003,4)
        for j in range(i+1):
            part(-.012+j*.006,.024,.014,.003,.002,.011,.001,3)
        for j in range(6):
            part(-.025+j*.01,.011,.041,.006,.006,.003,.001,3)
    else:
        part(0,.023,0,.46,.046,.32,.022,2)
        part(0,.166,0,.48,.258,.34,.03,1)
        part(0,.296,0,.47,.012,.333,.022,0)
        part(0,.17,.168,.427,.223,.015,.008,0)
        for j in range(8):
            x = -.14+(j%4)*.092
            y = .11+(j//4)*.05
            part(x,y,.18,.08,.028,.014,.004,2)
            part(x+.026,y,.188,.012,.004,.003,.001,4)
        part(0,.24,.183,.33,.051,.012,.006,5)
        part(-.078,.24,.191,.125,.005,.002,.001,4)
    renders.append(export(model,faces,accents[i] if tier else "#83d8c6"))
    scripts.append(f"""
    model {model}
    {{
        mesh = {model},
        texture = {model},
        scale = 1.0,
    }}
    item {name}
    {{
        DisplayCategory = Electronics,
        ItemType = base:normal,
        Weight = {3.5 if not tier else 0.15},
        Icon = {model},
        WorldStaticModel = {model},
    }}
""".rstrip())
    if tier in (128, 512, 65536):
        continue  # Existing saves can still mount disks made before the four-tier progression.
    recipes["Make"+name]="Assemble "+label
    skill_line = ""
    if tier == 0:
        inputs=["item 6 [Base.ElectronicsScrap]","item 2 [Base.ElectricWire]","item 2 [Base.SheetMetal]"]
    else:
        level = {256:2, 1024:4, 4096:6, 16384:8}[tier]
        skill_line = f"\n        timedAction = MakingElectrical,\n        SkillRequired = Electricity:{level},"
        if tier == 256:
            inputs=["item 4 [Base.ElectronicsScrap]", "item 2 [Base.ElectricWire]"]
        else:
            gem = {1024:"Diamond", 4096:"Emerald", 16384:"Amethyst"}[tier]
            inputs=[f"item 4 [CJSDigital.Disk{tier//4}]", f"item 1 [Base.{gem}]"]
            skill_line += "\n        OnTest = CJSDiskRecipes.canConsume,"
    scripts.append(f"""
    craftRecipe Make{name}
    {{
        category = Electrical,{skill_line}
        time = 80,
        Tags = InHandCraft,
        inputs
        {{
            {(','+chr(10)+'            ').join(inputs)},
        }}
        outputs
        {{
            item 1 CJSDigital.{name},
        }}
    }}""")
import json
translations=media/"lua/shared/Translate/EN"
translations.mkdir(parents=True,exist_ok=True)
for file,values in [("ItemName",names),("Recipes",recipes)]:
    (translations/(file+".json")).write_text(json.dumps(values,indent=2)+"\n")
(media/"scripts/cjs_disk_storage.txt").write_text("\n".join(scripts)+"\n}\n")
poster=Image.new("RGB",(512,512),"#172127")
poster.paste(renders[-1],(32,-4),renders[-1])
draw=ImageDraw.Draw(poster)
draw.text((28,426),"DISK STORAGE",font=ImageFont.truetype("DejaVuSans.ttf",42),fill="#a9e5dc")
poster.save(root/"poster.png")
