"""Run a checksum-pinned workflow validator (GitHub expressions and reusable jobs)."""
import hashlib
from pathlib import Path
import platform
import subprocess
import tarfile
import tempfile
from urllib.request import urlopen

VERSION='1.7.12'
SHA256='8aca8db96f1b94770f1b0d72b6dddcb1ebb8123cb3712530b08cc387b349a3d8'


def main():
    if platform.system()!='Linux' or platform.machine() not in {'x86_64','AMD64'}:
        raise RuntimeError('CI workflow lint uses the pinned Linux amd64 validator')
    url=f'https://github.com/rhysd/actionlint/releases/download/v{VERSION}/actionlint_{VERSION}_linux_amd64.tar.gz'
    with tempfile.TemporaryDirectory(prefix='naivisense-workflow-lint-') as folder:
        root=Path(folder);archive=root/'validator.tar.gz'
        with urlopen(url,timeout=60) as source:data=source.read(20*1024*1024+1)
        if len(data)>20*1024*1024 or hashlib.sha256(data).hexdigest()!=SHA256:
            raise RuntimeError('Workflow validator checksum/size verification failed')
        archive.write_bytes(data)
        with tarfile.open(archive) as source:
            member=source.getmember('actionlint')
            if not member.isfile():raise RuntimeError('Invalid workflow validator archive')
            binary=root/'actionlint';binary.write_bytes(source.extractfile(member).read());binary.chmod(0o700)
        subprocess.run([str(binary)],cwd=Path(__file__).resolve().parents[1],check=True,timeout=120)


if __name__=='__main__':main()
