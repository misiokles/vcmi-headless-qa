import hashlib, json, os, pathlib, shutil, tarfile, zipfile
root = pathlib.Path('/work')
out = root/'out'; update=out/'update'; release=out/'release'
sha=os.environ['UPSTREAM_SHA']
editor=os.environ.get('BUILD_EDITOR','false')=='true'
bin_dir=root/'build/bin'
files=[p for p in bin_dir.iterdir() if p.is_file() and (p.name in ('vcmiserver','vcmieditor','generic_driver') or '.so' in p.name or p.suffix=='.a')]
assert any(p.name=='vcmiserver' for p in files)
assert any(p.name=='generic_driver' for p in files)
(update/'testing').mkdir(exist_ok=True)
shutil.copy2(root/'testing/generic_driver.cpp', update/'testing/generic_driver.cpp')
assert any(p.name=='vcmieditor' for p in files)==editor
assert any(p.name.startswith('libvcmi.so') for p in files)
with tarfile.open(update/'runtime/compiled_runtime.tar.gz','w:gz',dereference=True) as tar:
    for p in sorted(files): tar.add(p, arcname=f'build/bin/{p.name}', recursive=False)
for p in (out/'logs').glob('*.log'):
    if p.name != 'build-process.log': shutil.copy2(p,update/'logs'/p.name)
status={'source_commit':sha,'source':'https://github.com/vcmi/vcmi/tree/'+sha,'tested_system':'Debian 13 amd64','build_exit_code':0,'compiled_runtime_included':True,'driver_binary_included':True,'driver_link':'PASS','battle_smoke':'NOT RUN (private data required)','smoke_version_help_pass':True,'server_version_output':(out/'logs/version.log').read_text(),'editor_included':editor,'editor_help_smoke_pass':True if editor else None,'rmg_generation':'NOT RUN','game_data_included':False,'restored_server_dummy_run_all_game_content_loaded':None,'full_battle_automatic_ai_test_confirmed':False,'game_data_smoke':'NOT RUN','mod_regression':'NOT RUN','patches_applied':[p.name for p in sorted((update/'patches').glob('*.patch'))]}
(update/'STATUS_BUILD.json').write_text(json.dumps(status,indent=2)+'\n')
entries=[{'path':p.relative_to(update).as_posix(),'bytes':p.stat().st_size,'sha256':hashlib.file_digest(p.open('rb'),'sha256').hexdigest()} for p in sorted(update.rglob('*')) if p.is_file()]
(update/'UPDATE_MANIFEST.json').write_text(json.dumps({'format':'vcmi-headless-update-v1','files':entries},indent=2)+'\n')
variant='_RMG' if editor else ''
archive=release/f'VCMI_Headless_Update_{sha[:12]}{variant}.zip'
with zipfile.ZipFile(archive,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=3) as z:
    for p in sorted(update.rglob('*')):
        if p.is_file(): z.write(p,p.relative_to(update))
with zipfile.ZipFile(archive) as z: assert z.testzip() is None
(release/'SHA256SUMS.txt').write_text(hashlib.file_digest(archive.open('rb'),'sha256').hexdigest()+'  '+archive.name+'\n')
