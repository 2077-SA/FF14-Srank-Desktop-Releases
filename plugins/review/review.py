"""Trusted review code. Never import or execute submitted files here."""
import hashlib, json, os, pathlib, re, stat, subprocess, sys, zipfile, io, datetime
REPO="2077-SA/FF14-Srank-Desktop-Releases"
ROOT=pathlib.Path("aether-candidate")
CAPS=set("status.page status.canvas timer settings storage action island.pinned appearance.skin appearance.pet appearance.pet-body appearance.lyrics appearance.icon appearance.font navigation.shortcuts card calendar.marker".split())
LICENSES=set("MIT Apache-2.0 BSD-2-Clause BSD-3-Clause CC0-1.0 CC-BY-4.0 GPL-3.0-only".split())
def require(ok, msg):
    if not ok: raise ValueError(msg)
def unique(pairs):
    d={}
    for k,v in pairs:
        require(k not in d,"duplicate JSON key")
        d[k]=v
    return d
def decode(data): return json.loads(data.decode("utf-8"),object_pairs_hook=unique)
def run(*args): return subprocess.check_output(args)
def api(path): return json.loads(run("gh","api",path))
def version(v):
    require(isinstance(v,str) and re.fullmatch(r"(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})",v),"version")
    return tuple(map(int,v.split(".")))
def inspect_package(data, receipt, login):
    require(type(receipt) is dict and set(receipt)=={"schema","plugin","version","sha256","size","license","rights_confirmed","local_validation"},"receipt fields")
    require(receipt["schema"]==1 and receipt["rights_confirmed"] is True and receipt["local_validation"]=="local-preflight-pass","receipt")
    require(receipt["license"] in LICENSES,"license")
    ident=receipt["plugin"]; ver=receipt["version"]; version(ver)
    require(isinstance(ident,str) and len(ident)<=100 and re.fullmatch(r"[a-z0-9][a-z0-9-]{0,31}(\.[a-z0-9][a-z0-9-]{0,39})+",ident) and ident.startswith(login+".") and not ident.startswith(("aether.","srank.")),"identity")
    require(0<len(data)<=20*1024**2 and type(receipt["size"]) is int and len(data)==receipt["size"] and hashlib.sha256(data).hexdigest()==receipt["sha256"],"ZIP hash/size")
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        infos=z.infolist(); require(3<=len(infos)<=100,"entry count")
        seen=set();total=0
        for e in infos:
            n=e.filename; mode=(e.external_attr>>16)&0xffff
            require(re.fullmatch(r"[A-Za-z0-9_-][A-Za-z0-9_.-]{0,95}",n) and n.lower() not in seen and not e.is_dir() and stat.S_IFMT(mode) in (0,stat.S_IFREG) and not (e.flag_bits&1),"unsafe ZIP entry")
            require(not n.endswith(".") and n.split(".")[0].upper() not in {"CON","PRN","AUX","NUL",*[f"COM{i}" for i in range(1,10)],*[f"LPT{i}" for i in range(1,10)]},"Windows reserved filename")
            require(n=="LICENSE" or pathlib.PurePosixPath(n).suffix.lower() in {".json",".js",".png",".ttf",".otf",".md",".txt"},"file type")
            require(e.file_size<=8*1024**2,"entry size");total+=e.file_size;require(total<=20*1024**2,"expansion budget");seen.add(n.lower())
        require("plugin.json" in z.namelist() and "cover.png" in z.namelist() and z.getinfo("plugin.json").file_size<=65536,"manifest/cover")
        m=decode(z.read("plugin.json"))
        require(type(m) is dict and m.get("id")==ident and m.get("version")==ver and m.get("api")==1 and m.get("runtime") in ("js","assets") and m.get("permissions")=={} and m.get("cover")=="cover.png","manifest")
        entry=m.get("entry","");require(isinstance(entry,str) and re.fullmatch(r"[A-Za-z0-9_-]{1,64}\.(js|json)",entry) and entry in z.namelist(),"entry")
        require((m["runtime"]=="js" and entry.endswith(".js")) or (m["runtime"]=="assets" and entry.endswith(".json")),"entry runtime")
        caps=m.get("capabilities");require(type(caps) is list and 0<len(caps)<=len(CAPS) and all(type(c) is str and c in CAPS for c in caps) and len(set(caps))==len(caps),"capabilities")
        require(m.get("owner") in ("status","appearance","pages","tasks","calendar","music","focus","health","weather","performance","wireless","shelf","mail","quota"),"owner")
        for k in ("name","author"):
            require(isinstance(m.get(k),str) and 0<len(m[k])<=100 and not any(ord(c)<32 or 127<=ord(c)<160 for c in m[k]),"display text")
        require(z.testzip() is None,"CRC")
        return m
def collect(number, merged):
    require(re.fullmatch(r"[1-9][0-9]{0,9}",number),"PR number")
    pr=api(f"repos/{REPO}/pulls/{number}")
    require(pr["base"]["repo"]["full_name"]==REPO and pr["base"]["ref"]=="aether-submissions","wrong base")
    if merged: require(pr["merged"] is True and pr["state"]=="closed","maintainer merge required")
    login=pr["user"]["login"].lower();uid=pr["user"]["id"];head=pr["head"]["sha"]
    require(re.fullmatch(r"[a-z0-9][a-z0-9-]{0,31}",login) and type(uid) is int and re.fullmatch(r"[0-9a-f]{40}",head),"author/head")
    files=api(f"repos/{REPO}/pulls/{number}/files?per_page=3")
    require(pr["changed_files"]==2 and len(files)==2 and all(f["status"]=="added" for f in files),"exactly two added files required")
    paths={f["filename"] for f in files}
    receipts=[p for p in paths if p.endswith("/submission.json")]
    require(len(receipts)==1,"receipt path")
    p=receipts[0]; pattern=rf"plugins/submissions/{re.escape(login)}/[a-z0-9.-]+/[0-9.]+/submission\.json"
    require(re.fullmatch(pattern,p),"receipt path")
    zip_path=p.removesuffix("submission.json")+"plugin.zip"
    require(paths=={p,zip_path},"unexpected files")
    subprocess.run(["git","fetch","--no-tags","origin",f"refs/pull/{number}/head"],check=True)
    require(run("git","rev-parse","FETCH_HEAD").decode().strip()==head,"PR changed; retry")
    for path in (p,zip_path):
        info=run("git","ls-tree",head,"--",path).decode()
        require(info.startswith("100644 blob "),"regular git blob required")
    require(int(run("git","cat-file","-s",f"{head}:{p}"))<=65536,"receipt size")
    require(int(run("git","cat-file","-s",f"{head}:{zip_path}"))<=20*1024**2,"ZIP blob size")
    raw=run("git","show",f"{head}:{p}");receipt=decode(raw)
    data=run("git","show",f"{head}:{zip_path}")
    m=inspect_package(data,receipt,login)
    require(p==f"plugins/submissions/{login}/{m['id']}/{m['version']}/submission.json","identity path")
    ROOT.mkdir(exist_ok=False);(ROOT/"plugin.zip").write_bytes(data)
    meta={"receipt":receipt,"manifest":m,"login":login,"user_id":uid,"head":head,"pr":number}
    (ROOT/"meta.json").write_text(json.dumps(meta,ensure_ascii=False),encoding="utf-8")
    source=ROOT/"source";source.mkdir()
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        for f in z.infolist(): (source/f.filename).write_bytes(z.read(f))
    print("Static review passed. SHA-256:",receipt["sha256"])
def publish(store_dir, expected_head, expected_hash):
    meta=decode((ROOT/"meta.json").read_bytes());r=meta["receipt"];m=meta["manifest"]
    require(meta["head"]==expected_head and r["sha256"]==expected_hash,"native-approved identity mismatch")
    store=pathlib.Path(store_dir)/"plugins";stable=store/"stable";catalog=stable/"catalog.json";owners_path=store/"community-owners.json"
    idx=decode(catalog.read_bytes());require(idx["format"]==1 and type(idx["plugins"]) is list,"store schema")
    owners=decode(owners_path.read_bytes()) if owners_path.exists() else {}
    require(type(owners) is dict,"owners registry")
    for row in idx["plugins"]:
        ident=row["id"];ver=row["version"];version(ver)
        require(re.fullmatch(r"[a-z0-9][a-z0-9.-]{1,99}",ident),"existing ID")
        data=(stable/f"plugin-{ident}-{ver}.zip").read_bytes()
        require(hashlib.sha256(data).hexdigest()==row["sha256"] and len(data)==row["size"],"existing store package changed")
    old=[p for p in idx["plugins"] if p["id"]==m["id"]]
    require(len(old)<=1,"duplicate catalog ID")
    if old:
        require(owners.get(m["id"])==meta["user_id"],"not current owner")
        require(version(m["version"])>version(old[0]["version"]),"non-increasing version")
    else: require(m["id"] not in owners,"reserved old owner")
    owners[m["id"]]=meta["user_id"]
    dest=stable/f"plugin-{m['id']}-{m['version']}.zip";require(not dest.exists(),"version package already exists")
    data=(ROOT/"plugin.zip").read_bytes();require(hashlib.sha256(data).hexdigest()==r["sha256"],"candidate changed")
    row={"id":m["id"],"name":m["name"],"author":m["author"],"version":m["version"],"size":len(data),"sha256":r["sha256"],"owner":m["owner"],"presentation":{"updated_on":datetime.date.today().isoformat()}}
    idx["plugins"]=[p for p in idx["plugins"] if p["id"]!=m["id"]]+[row]
    dest.write_bytes(data)
    catalog.write_text(json.dumps(idx,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
    owners_path.write_text(json.dumps(owners,indent=2,sort_keys=True)+"\n",encoding="utf-8")
    print("Prepared verified plugin",m["id"],m["version"])
if __name__=="__main__":
    if sys.argv[1]=="collect": collect(sys.argv[2],sys.argv[3]=="merged")
    elif sys.argv[1]=="publish": publish(*sys.argv[2:])
    else: raise ValueError("unknown operation")
