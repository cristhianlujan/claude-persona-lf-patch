import base64, hashlib, json, pathlib, sys

def decode(s):
    data=base64.b64decode(s,validate=True); out=bytearray(); i=0
    while i<len(data):
        flag=data[i]; i+=1
        for bit in range(8):
            if i==len(data): break
            if flag&(1<<bit):
                if i+3>len(data): raise ValueError('TRUNCATED')
                d=(data[i]<<8)|data[i+1]; l=data[i+2]+3; i+=3
                if not 0<d<=len(out): raise ValueError('BAD_DISTANCE')
                for _ in range(l): out.append(out[-d])
            else: out.append(data[i]); i+=1
    return bytes(out)

def verify_bundle(raw):
    b=json.loads(raw)
    for f in b['files']:
        content=f['content'].encode('utf-8')
        actual=hashlib.sha1(b'blob '+str(len(content)).encode()+b'\x00'+content).hexdigest()
        if actual!=f['sha']: raise ValueError(f"BLOB_HASH_MISMATCH {f['path']} {actual} {f['sha']}")
    return b

if __name__=='__main__':
    raw=decode(''.join(sys.stdin.read().split()))
    b=verify_bundle(raw); dest=pathlib.Path(__file__).parent/'fixtures'/f"pr{b['pr']}.json"
    dest.write_bytes(raw); print(dest, len(raw),hashlib.sha256(raw).hexdigest(), 'verified Git blob hashes',len(b['files']))
