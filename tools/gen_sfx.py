# Generates the sound set with the ElevenLabs Sound Effects API (key injected by the environment proxy).
# Run from an empty folder, then convert to OGG as described in docs/ASSET_PIPELINE.md.
import json,urllib.request,ssl,sys,os,concurrent.futures as cf
ctx=ssl.create_default_context(cafile='/root/.ccr/ca-bundle.crt')
SOUNDS={
 "shot_arrow":("Single wooden bow release and arrow whoosh, short, dry, medieval, close",0.6),
 "shot_bolt":("Heavy ballista firing: thick rope twang and deep wooden thunk, large bolt whoosh",1.0),
 "shot_shell":("Medieval cannon shot, short punchy boom with brief smoke hiss, outdoors",1.2),
 "shot_frost":("Short icy magic cast, crystalline shimmer and cold whoosh",0.8),
 "shot_beam":("Short arcane energy zap, bright magical pulse, clean",0.7),
 "shot_vial":("Glass vial thrown, quick whoosh with faint liquid slosh",0.7),
 "hit_shell":("Cannonball impact explosion on dirt, debris and thud, short",1.2),
 "death":("Short goblin creature death grunt, small monster yelp, not human",0.7),
 "leak":("Dull alarm bell struck once with a heavy wooden gate thud, ominous",1.3),
 "build":("Stone blocks and timber placed quickly, hammer knocks, construction complete, short",1.2),
 "upgrade":("Hammer on anvil twice followed by a short bright rising chime, upgrade complete",1.3),
 "sell":("Handful of gold coins dropped into a leather pouch, short",0.8),
 "wave_start":("Medieval war horn blown once in the distance, deep and ominous",2.5),
 "boss":("Massive deep war horn with low war drums, menacing boss arrival, cinematic",3.5),
 "wave_clear":("Short triumphant brass fanfare sting, medieval, three notes",1.8),
 "victory":("Triumphant medieval orchestral victory fanfare with brass and drums",4.0),
 "defeat":("Somber low brass and a tolling bell, defeat, castle has fallen",4.0),
 "meteor":("Fiery meteor falling from the sky, roaring descending whoosh",1.2),
 "meteor_impact":("Huge fiery meteor impact explosion, deep rumble and crackling flames",2.0),
 "frost_nova":("Large ice magic burst, flash freeze crackle, crystalline shockwave",1.6),
 "barrier":("Magical protective shield activating, warm shimmering hum rising, holy",1.6),
 "ui_tap":("Soft short wooden UI click, single tap",0.5),
 "error":("Short low dull thud, negative UI feedback, soft",0.5),
 "ambience_greenvale":("Peaceful forest valley ambience: birdsong, gentle river flowing, light breeze in leaves, seamless loop",22.0),
}
def gen(item):
    name,(text,dur)=item
    out=f"{name}.mp3"
    if os.path.exists(out) and os.path.getsize(out)>2000: return name,"cached"
    body=json.dumps({"text":text,"duration_seconds":dur,"prompt_influence":0.4}).encode()
    req=urllib.request.Request("https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128",data=body,headers={"xi-api-key":"proxy-injected","Content-Type":"application/json"})
    try:
        d=urllib.request.urlopen(req,context=ctx,timeout=180).read(); open(out,'wb').write(d); return name,len(d)
    except urllib.error.HTTPError as e:
        return name,f"HTTP {e.code} {e.read()[:300]}"
    except Exception as e:
        return name,repr(e)
only=sys.argv[1:]
items=[(k,v) for k,v in SOUNDS.items() if not only or k in only]
with cf.ThreadPoolExecutor(3) as ex:
    for r in ex.map(gen,items): print(r)
