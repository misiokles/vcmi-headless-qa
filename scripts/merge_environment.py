#!/usr/bin/env python3
"""Combine a verified CI update with the original private environment locally."""
import argparse, hashlib, json, pathlib, zipfile

def sha(data): return hashlib.sha256(data).hexdigest()
def load(z, prefix, manifest_name):
    manifest=json.loads(z.read(prefix+manifest_name))
    result={}
    for item in manifest['files']:
        name=item['path']; p=pathlib.PurePosixPath(name)
        if p.is_absolute() or '..' in p.parts or '\\' in name or name in result: raise ValueError(f'Unsafe/duplicate path: {name}')
        data=z.read(prefix+name)
        if len(data)!=item['bytes'] or sha(data)!=item['sha256']: raise ValueError(f'Invalid hash: {name}')
        result[name]=data
    return result

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('base',type=pathlib.Path); parser.add_argument('update',type=pathlib.Path); parser.add_argument('output',type=pathlib.Path)
    args=parser.parse_args()
    if args.output.exists(): raise SystemExit('Output already exists; choose a new filename.')
    with zipfile.ZipFile(args.base) as z:
        manifests=[n for n in z.namelist() if n.endswith('/MANIFEST.json') and n.count('/')==1]
        if len(manifests)!=1: raise ValueError('Expected original environment manifest')
        prefix=manifests[0].removesuffix('MANIFEST.json'); base=load(z,prefix,'MANIFEST.json')
    with zipfile.ZipFile(args.update) as z: update=load(z,'','UPDATE_MANIFEST.json')
    required={'source/vcmi-develop.zip','runtime/compiled_runtime.tar.gz','dependencies/VCMI_Debian13_Libraries.zip','STATUS_BUILD.json','testing/generic_driver.cpp'}
    if not required <= update.keys(): raise ValueError('Incomplete update')
    if any(n not in required and not n.startswith(('patches/','logs/')) for n in update): raise ValueError('Unexpected update files')
    status=json.loads(update['STATUS_BUILD.json'])
    if status['build_exit_code']!=0 or status['smoke_version_help_pass'] is not True or status.get('driver_binary_included') is not True or status.get('driver_link')!='PASS': raise ValueError('Build or tester link did not pass smoke tests')
    if status.get('editor_included'): raise ValueError('Use server-only update for the standard private battle environment')
    if 'data_user/txts.zip' not in base: raise ValueError('Private base must contain data_user/txts.zip')
    # Old logs and patches describe a different source revision. Keep tests as historical sources only.
    base={n:data for n,data in base.items() if not n.startswith(('logs/','patches/')) and n not in {'README_PL.md','ODTWORZ_W_NOWEJ_ROZMOWIE.txt'}}
    base.update(update)
    base['scripts/check_battles.sh']=(pathlib.Path(__file__).with_name('check_battles.sh')).read_bytes()
    base['scripts/restore_offline.sh']=(pathlib.Path(__file__).with_name('restore_updated.sh')).read_bytes()
    base['README_PL.md']=(f"# VCMI Headless Test Environment\n\nCommit: {status['source_commit']}\n\nKompilacja, linkowanie testera, --version i --help: PASS w CI. Inicjalizacja danych gry, bitwy i regresja modów: NOT RUN. Testy i mody z pierwotnego archiwum pozostają materiałem historycznym, nie potwierdzają działania nowej wersji.\n\nDane Heroes III pochodzą z lokalnego archiwum. Nie publikuj ich. Przywracanie w świeżym katalogu na Debianie 13 amd64: `bash scripts/restore_offline.sh`, następnie `bash scripts/check_server.sh` oraz `bash scripts/check_battles.sh`. Nie używaj katalogu restored ze starszej wersji. Sprawdź logi; w razie problemów zachowaj poprzednią działającą paczkę.\n").encode()
    base['ODTWORZ_W_NOWEJ_ROZMOWIE.txt']=b'Przywroc srodowisko z tej paczki i uruchom scripts/check_server.sh oraz scripts/check_battles.sh. Nie zakladaj, ze stare testy przeszly na nowym commicie.\n'
    manifest={'format':'vcmi-headless-backup-v1','file_count':len(base),'files':[{'path':n,'bytes':len(d),'sha256':sha(d)} for n,d in sorted(base.items())]}
    with zipfile.ZipFile(args.output,'x',compression=zipfile.ZIP_DEFLATED,compresslevel=3) as z:
        for n,d in sorted(base.items()): z.writestr(prefix+n,d)
        z.writestr(prefix+'MANIFEST.json',json.dumps(manifest,indent=2)+'\n')
    with zipfile.ZipFile(args.output) as z:
        if z.testzip() is not None: raise ValueError('Output CRC failure')
    print(f'Created {args.output}; upstream {status["source_commit"]}; game-data smoke still NOT RUN')
if __name__=='__main__': main()
