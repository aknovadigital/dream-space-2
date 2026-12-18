"""Dream Space storage migration. Requires Python 3.10+ and current boto3.
Set SB_ENDPOINT (project S3 URL), SB_REGION,
SB_ACCESS_KEY_ID, SB_SECRET_ACCESS_KEY, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY
in a trusted runner. Use a dedicated private R2 bucket with no public domains.
Never commit credentials. Run without arguments for source counts first.
Run --copy then --verify with writes paused before switching clients.
All buckets keep separate prefixes. Nothing is deleted or overwritten.
"""
import argparse
from contextlib import closing
from hashlib import sha256
import os
import re
from tempfile import TemporaryFile

def client(prefix, endpoint, region):
    import boto3
    from botocore.config import Config
    return boto3.client("s3", endpoint_url=endpoint, region_name=region,
        aws_access_key_id=os.environ[prefix+"_ACCESS_KEY_ID"],
        aws_secret_access_key=os.environ[prefix+"_SECRET_ACCESS_KEY"],
        config=Config(signature_version="s3v4", s3={"addressing_style":"path"},
                      retries={"mode":"standard","max_attempts":5},
                      request_checksum_calculation="when_required",
                      response_checksum_validation="when_required"))

def inventory(source):
    result = {}
    for b in source.list_buckets()["Buckets"]:
        bucket = b["Name"]
        result[bucket] = {}
        pages = source.get_paginator("list_objects_v2").paginate(Bucket=bucket)
        for page in pages:
            for item in page.get("Contents", []):
                result[bucket][item["Key"]] = (item["Size"], item["ETag"], item["LastModified"])
    return result

def digest(obj, output=None):
    h = sha256()
    size = 0
    with closing(obj["Body"]) as body:
        while chunk := body.read(1024*1024):
            h.update(chunk)
            size += len(chunk)
            if output is not None:
                output.write(chunk)
    if size != obj["ContentLength"]:
        raise IOError("Incomplete download")
    return size, h.digest()

def transfer(src, dst, target, snapshot, copy):
    checked = written = 0
    for bucket, files in snapshot.items():
        for key, (size, etag, _) in files.items():
            dest = dict(Bucket=target, Key=bucket+"/"+key)
            if any(part in (".","..") for part in key.split("/")):
                raise ValueError("Unsafe path component")
            with TemporaryFile() as temp:
                obj = src.get_object(Bucket=bucket, Key=key)
                expected = digest(obj, temp)
                if expected[0] != size or obj["ETag"] != etag:
                    raise RuntimeError("Source changed during transfer")
                headers = {k:obj[k] for k in ("ContentType","ContentEncoding",
                    "ContentDisposition","ContentLanguage","CacheControl","Metadata") if k in obj}
                try:
                    remote = dst.get_object(**dest)
                except dst.exceptions.NoSuchKey:
                    if not copy:
                        raise
                    temp.seek(0)
                    dst.put_object(**dest, **headers, Body=temp, IfNoneMatch="*")
                    written += 1
                    remote = dst.get_object(**dest)
                if digest(remote) != expected or any(remote.get(k) != v for k,v in headers.items()):
                    raise IOError(f"Content or metadata mismatch at {bucket}/{key}")
                checked += 1
                if checked % 100 == 0:
                    print("Verified", checked, flush=True)
    if inventory(src) != snapshot:
        raise RuntimeError("Source inventory changed. Reconcile and verify again.")
    return written, checked

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--copy", action="store_true")
    mode.add_argument("--verify", action="store_true")
    args = parser.parse_args()
    url = os.environ["SB_ENDPOINT"].rstrip("/")
    if not re.fullmatch(r"https://kctgrsqxkflbqihctmor(?:\.storage)?\.supabase\.co/storage/v1/s3", url):
        raise ValueError("Check Dream Space S3 endpoint")
    source = client("SB", url, os.environ["SB_REGION"])
    snapshot = inventory(source)
    for name, files in snapshot.items():
        print(name, len(files), "objects,", sum(v[0] for v in files.values()), "bytes")
    if args.copy or args.verify:
        account = "d0a6adad0f9ebfb59eada0da468a519b"
        if os.environ.get("R2_ACCOUNT_ID",account) != account:
            raise ValueError("Check R2 account ID")
        dst = client("R2", f"https://{account}.r2.cloudflarestorage.com", "auto")
        target = "dream-space-media"
        if os.environ.get("R2_BUCKET",target) != target:
            raise ValueError("Only Dream Space media bucket is allowed")
        dst.head_bucket(Bucket=target)
        written, checked = transfer(source, dst, target, snapshot, args.copy)
        print("New copies:", written, "Verified:", checked)

if __name__ == "__main__":
    main()
