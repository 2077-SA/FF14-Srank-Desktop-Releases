import hashlib, io, json, pathlib, tempfile, unittest, zipfile, stat
import review
def pkg(ident="demo.wave",ver="1.0.0",extra=None,permissions=None):
    m={"id":ident,"version":ver,"api":1,"runtime":"js","entry":"main.js","cover":"cover.png","permissions":permissions if permissions is not None else {},"capabilities":["status.page"],"owner":"status","name":"Test Wave","author":"demo"}
    b=io.BytesIO()
    with zipfile.ZipFile(b,"w") as z:
        z.writestr("plugin.json",json.dumps(m));z.writestr("main.js","function refresh(){return {}}");z.writestr("cover.png",b"fixture")
        if extra:
            for n,v in extra: z.writestr(n,v)
    data=b.getvalue()
    receipt={"schema":1,"plugin":ident,"version":ver,"sha256":hashlib.sha256(data).hexdigest(),"size":len(data),"license":"MIT","rights_confirmed":True,"local_validation":"local-preflight-pass"}
    return data,receipt
class TestReview(unittest.TestCase):
    def test_valid(self):
        d,r=pkg();self.assertEqual(review.inspect_package(d,r,"demo")["id"],"demo.wave")
    def test_reject(self):
        cases=[pkg("aether.wave"),pkg("demo.wave",permissions={"network":True}),pkg(extra=[("../evil.js",b"x")]),pkg(extra=[("MAIN.js",b"x")]),pkg(extra=[("evil.exe",b"x")]),pkg(extra=[("CON.txt",b"x")]),pkg(extra=[("large.txt",b"x"*(8*1024**2+1))])]
        d,r=pkg();cases.append((d+b"x",r));cases.append((d,{**r,"license":"unknown"}))
        for data,receipt in cases:
            with self.subTest(id=receipt["plugin"],size=len(data)):
                with self.assertRaises(ValueError):review.inspect_package(data,receipt,"demo")
    def test_publish_and_ownership(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=pathlib.Path(tmp);oldroot=review.ROOT;review.ROOT=p/"candidate";review.ROOT.mkdir()
            try:
                stable=p/"store/plugins/stable";stable.mkdir(parents=True)
                catalog=stable/"catalog.json";catalog.write_text('{"format":1,"plugins":[]}')
                def prepare(ver,uid):
                    data,r=pkg(ver=ver);m=review.inspect_package(data,r,"demo")
                    (review.ROOT/"plugin.zip").write_bytes(data);(review.ROOT/"meta.json").write_text(json.dumps({"receipt":r,"manifest":m,"head":"a"*40,"login":"demo","user_id":uid}))
                    return r["sha256"]
                h=prepare("1.0.0",10);review.publish(str(p/"store"),"a"*40,h)
                self.assertEqual(json.loads(catalog.read_text())["plugins"][0]["version"],"1.0.0")
                h=prepare("1.1.0",11)
                with self.assertRaises(ValueError):review.publish(str(p/"store"),"a"*40,h)
                h=prepare("1.0.0",10)
                with self.assertRaises(ValueError):review.publish(str(p/"store"),"a"*40,h)
                h=prepare("1.1.0",10);review.publish(str(p/"store"),"a"*40,h)
                self.assertEqual(json.loads(catalog.read_text())["plugins"][0]["version"],"1.1.0")
                self.assertTrue((stable/"plugin-demo.wave-1.0.0.zip").exists())
            finally:review.ROOT=oldroot
if __name__=="__main__":unittest.main()
