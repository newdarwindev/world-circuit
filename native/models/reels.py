"""Reconcile scored-free local game observations and pack lossless JPEG frame references."""
from pathlib import Path
import hashlib,json,sys,os
HERE=Path(__file__).resolve().parent
directory=HERE.parent/"project"/"screenings"
stage=json.loads((HERE/"stage.json").read_text())
def sha(data):
    return hashlib.sha256(data).hexdigest()
def load(label):
    root=next((Path(src) for src in sys.argv[1:] if (Path(src)/(label+'.json')).exists()),directory)
    rows=json.loads((root/(label+'.json')).read_bytes())
    movie=(root/(label+'.frames')).read_bytes()
    assert rows["schema"]=="wc-stage-record/1" and rows["mode"]==label and not rows["errors"]
    assert rows["bytes"]==len(movie) and rows["sha256"]==sha(movie)
    assert rows["size"]==[1200,720] and rows["fps"]==24 and len(rows["frames"])==144
    assert rows["original"]==stage["game"] and rows["product"]==stage["stage"]
    clips={}
    distinct=set()
    dst=bytearray()
    for frame in rows["frames"]:
        off,n,shot=frame
        data=movie[off:off+n]
        assert 20<n<1000000 and len(data)==n and data.startswith(b'\xff\xd8') and data.endswith(b'\xff\xd9')
        assert shot["mode"]==label and shot["board"]["phase"] in ["play","watch"]
        assert len(shot["board"]["items"]) in range(1,151)
        if label=="director-cut":assert "cue" in shot["board"]
        distinct.add(json.dumps([shot["board"]["items"],shot["board"].get("cue")]))
        key=sha(data)
        if key not in clips:
            clips[key]=len(dst)
            dst.extend(data)
        frame[0]=clips[key]
    assert len(clips)==rows['measure']['images'] and len(distinct)==rows['measure']['states'] and len(distinct)>1
    rows["bytes"]=len(dst)
    rows["sha256"]=sha(dst)
    record=(json.dumps(rows,sort_keys=True,ensure_ascii=False,separators=(',',':'))+'\n').encode()
    return bytes(dst),record,dict(bytes=len(dst),index=sha(record),sha256=rows["sha256"],**rows["measure"])
def compile_screens(check):
    def emit(name,content):
        f=directory/name
        if check:
            if f.read_bytes()!=content:raise ValueError(name)
        else:
            f.write_bytes(content)
    directory.mkdir(parents=True,exist_ok=True)
    records={}
    for label in sorted(stage["modes"]):
        payload,index,r=load(label)
        emit(label+".json",index)
        emit(label+".frames",payload)
        records[label]=r
    out=dict(schema="wc-native-reels/1",product=stage["stage"],fps=24,length=144,modes=records)
    emit("index.json",(json.dumps(out,indent=2,sort_keys=True)+"\n").encode())
    print("Validated",len(records),"native previews",sum(r["bytes"] for r in records.values()),"bytes")
if __name__=="__main__":
    os.umask(0o077)
    compile_screens("--check" in sys.argv)
