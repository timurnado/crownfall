"""Split a safetensors checkpoint into one file per top-level prefix, without loading it.

    python tools/gen3d/split_safetensors.py model.fp16.safetensors out_dir

Hunyuan3D-2mini ships one 3.8 GB file (conditioner 2.3, model 1.1, vae 0.4 GB).
Loading it whole needs that much free commit memory on Windows; the parts can be
loaded one at a time straight onto the GPU (hunyuan_shape.py --split). Reads by
byte range, so this script itself needs almost no memory.
"""
import json, os, struct, sys

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
with open(src, "rb") as f:
    n = struct.unpack("<Q", f.read(8))[0]
    header = json.loads(f.read(n))
    base = 8 + n
    groups = {}
    for k, v in header.items():
        if k != "__metadata__":
            groups.setdefault(k.split(".")[0], []).append(k)
    for g, keys in groups.items():
        keys.sort(key=lambda k: header[k]["data_offsets"][0])
        h, off = {}, 0
        for k in keys:
            s, e = header[k]["data_offsets"]
            h[k[len(g) + 1:]] = {"dtype": header[k]["dtype"], "shape": header[k]["shape"], "data_offsets": [off, off + e - s]}
            off += e - s
        hb = json.dumps(h).encode()
        hb += b" " * (-len(hb) % 8)
        with open(os.path.join(out, g + ".safetensors"), "wb") as o:
            o.write(struct.pack("<Q", len(hb))); o.write(hb)
            for k in keys:
                s, e = header[k]["data_offsets"]
                f.seek(base + s)
                left = e - s
                while left:
                    chunk = f.read(min(left, 64 << 20)); o.write(chunk); left -= len(chunk)
        print(f"{g}: {len(keys)} tensors, {off / 1e9:.2f} GB")
