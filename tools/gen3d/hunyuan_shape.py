"""Image -> untextured mesh with Hunyuan3D-2mini (Tencent Hunyuan 3D 2.0 Community License).

    HF_HOME=/c/gen3d/hunyuan/hf /c/gen3d/hunyuan/venv/Scripts/python tools/gen3d/hunyuan_shape.py \
        --repo /c/gen3d/hunyuan/Hunyuan3D-2 --split /c/gen3d/hunyuan/mini_split \
        art/concepts/enemies/orc_guard_solo.png /c/gen3d/hunyuan/out/orc_guard.glb

Writes the raw mesh (100k+ triangles, no colour) and the background-removed input
(<out>.input.png); `hunyuan_color.py` turns that into a game GLB. Raw files are
large: keep them outside the repo. See tools/gen3d/README.md ("Hunyuan3D-2mini").

Memory: fp16 weights throughout. Without --split it is the stock loader with CPU
offload (accelerate) and FlashVDM, which needs ~8 GB of free Windows commit
memory. With --split (folder made by split_safetensors.py) it runs in two child
processes so only part of the model exists at a time: first the image encoder
(DINOv2-giant, 2.3 GB) writes the image condition to disk, then the DiT (1.1 GB)
and the VAE (0.4 GB) turn it into a mesh. Weights are read tensor by tensor
straight onto the GPU (no memory-mapped file). On Windows, GPU allocations count
against the commit limit too, so this is what fits on a machine with ~4 GB free.
"""
import argparse, json, os, struct, subprocess, sys, time
ap = argparse.ArgumentParser()
ap.add_argument("image"); ap.add_argument("out")
ap.add_argument("--repo", required=True, help="Hunyuan3D-2 checkout")
ap.add_argument("--model", default="tencent/Hunyuan3D-2mini")
ap.add_argument("--subfolder", default="hunyuan3d-dit-v2-mini")
ap.add_argument("--split", help="folder from split_safetensors.py with config.yaml")
ap.add_argument("--stage", choices=["all", "bg", "cond", "shape"], default="all", help=argparse.SUPPRESS)
ap.add_argument("--steps", type=int, default=50)
ap.add_argument("--guidance", type=float, default=5.0)
ap.add_argument("--octree", type=int, default=384)
ap.add_argument("--seed", type=int, default=1234)
a = ap.parse_args()
sys.path.insert(0, a.repo)
COND = a.out + ".cond.pt"
if a.split and a.stage == "all":
    # each stage in its own process; this parent stays small (no torch)
    for stage in ("bg", "cond", "shape"):
        subprocess.run([sys.executable, *sys.argv, "--stage", stage], check=True)
    sys.exit(0)
import numpy as np
if a.stage == "bg":
    from PIL import Image
    img = Image.open(a.image).convert("RGBA")
    if np.array(img)[:, :, 3].min() == 255:
        import rembg
        # u2net (Apache-2.0), as for TripoSR; newer rembg defaults to a non-commercial model
        img = rembg.remove(img.convert("RGB"), session=rembg.new_session("u2net"))
    img.save(a.out + ".input.png")
    sys.exit(0)
import torch


def read_tensors(path):
    """Tensor by tensor from disk to the GPU: no memory-mapped file, so host memory stays small."""
    kinds = {"F16": torch.float16, "F32": torch.float32, "BF16": torch.bfloat16, "I64": torch.int64}
    out = {}
    with open(path, "rb") as f:
        n = struct.unpack("<Q", f.read(8))[0]
        header = json.loads(f.read(n))
        for k, v in header.items():
            if k == "__metadata__":
                continue
            s, e = v["data_offsets"]
            f.seek(8 + n + s)
            buf = bytearray(f.read(e - s))
            t = torch.frombuffer(buf, dtype=kinds[v["dtype"]]) if buf else torch.empty(0, dtype=kinds[v["dtype"]])
            out[k] = t.reshape(v["shape"]).to("cuda")
    return out


def no_init():
    """Skip random weight init (the checkpoint overwrites it anyway)."""
    keep = lambda t, *x, **k: t
    for n in ["normal_", "uniform_", "trunc_normal_", "kaiming_uniform_", "kaiming_normal_",
              "xavier_uniform_", "xavier_normal_", "constant_", "zeros_", "ones_", "orthogonal_"]:
        setattr(torch.nn.init, n, keep)
    torch.Tensor.normal_ = keep
    torch.Tensor.uniform_ = keep


def load_parts(folder, names):
    import yaml
    from hy3dgen.shapegen.pipelines import instantiate_from_config, Hunyuan3DDiTFlowMatchingPipeline
    cfg = yaml.safe_load(open(os.path.join(folder, "config.yaml")))
    no_init()
    torch.set_default_dtype(torch.float16)
    pipe = Hunyuan3DDiTFlowMatchingPipeline.__new__(Hunyuan3DDiTFlowMatchingPipeline)
    pipe.kwargs = {}
    for name in names:
        with torch.device("cuda"):
            m = instantiate_from_config(cfg[name])
        m.load_state_dict(read_tensors(os.path.join(folder, name + ".safetensors")), strict=name != "vae")
        m.eval()
        setattr(pipe, name, m)
        torch.cuda.empty_cache()
    torch.set_default_dtype(torch.float32)
    pipe.image_processor = instantiate_from_config(cfg["image_processor"])
    pipe.scheduler = instantiate_from_config(cfg["scheduler"])
    type(pipe).device = property(lambda s: torch.device("cuda"))
    type(pipe).dtype = property(lambda s: torch.float16)
    return pipe


def remove_bg():
    from PIL import Image
    if a.stage == "all":
        subprocess.run([sys.executable, *sys.argv, "--stage", "bg"], check=True)
    return Image.open(a.out + ".input.png")


def finish(mesh, t):
    from hy3dgen.shapegen import FloaterRemover, DegenerateFaceRemover
    mesh = FloaterRemover()(mesh)
    mesh = DegenerateFaceRemover()(mesh)
    mesh.export(a.out)
    peak = torch.cuda.max_memory_allocated() / 2**30
    print(f"{a.out}: {len(mesh.faces)} faces, {time.time() - t:.0f} s, peak VRAM {peak:.1f} GB")


t = time.time()

if a.stage == "cond":
    img = remove_bg()
    pipe = load_parts(a.split, ["conditioner"])
    with torch.inference_mode():
        inputs = pipe.prepare_image(img)
        image = inputs.pop("image")
        cond = pipe.encode_cond(image=image, additional_cond_inputs=inputs,
                                do_classifier_free_guidance=a.guidance >= 0, dual_guidance=False)
    torch.save({k: v.cpu() for k, v in cond.items()}, COND)
    print(f"condition: {[tuple(v.shape) for v in cond.values()]}, {time.time() - t:.0f} s")
elif a.stage == "shape":
    pipe = load_parts(a.split, ["model", "vae"])
    cond = {k: v.cuda() for k, v in torch.load(COND).items()}
    pipe.prepare_image = lambda image: {"image": torch.zeros(1, 3, 2, 2, device="cuda", dtype=torch.float16)}
    pipe.encode_cond = lambda **k: cond
    mesh = pipe(image="unused", num_inference_steps=a.steps, guidance_scale=a.guidance,
                octree_resolution=a.octree, num_chunks=8000,
                generator=torch.manual_seed(a.seed), output_type="trimesh")[0]
    os.remove(COND)
    finish(mesh, t)
else:
    from hy3dgen.shapegen import Hunyuan3DDiTFlowMatchingPipeline
    pipe = Hunyuan3DDiTFlowMatchingPipeline.from_pretrained(
        a.model, subfolder=a.subfolder, use_safetensors=True, variant="fp16", dtype=torch.float16)
    pipe.enable_flashvdm()
    try:
        pipe.enable_model_cpu_offload()
    except AttributeError as e:  # upstream shapegen pipeline lacks `components`; 3.8 GB fp16 fits an 8 GB card
        print(f"CPU offload unavailable ({e}); whole model on the GPU")
    mesh = pipe(image=remove_bg(), num_inference_steps=a.steps, guidance_scale=a.guidance,
                octree_resolution=a.octree, num_chunks=8000,
                generator=torch.manual_seed(a.seed), output_type="trimesh")[0]
    finish(mesh, t)
