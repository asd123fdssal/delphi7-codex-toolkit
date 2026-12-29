"""Exact public source inventory without Git, credentials or private inputs."""
import argparse,ast,hashlib,json,os,re,stat
from pathlib import Path
def verify(root,distribution_only=False):
 # Stable-checkout audit, not a race-resistant installation authorization gate.
 root=Path(os.path.abspath(root))
 def valid_name(name):
  if type(name) is not str or not re.fullmatch(r'[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+)*',name) or any(x in ('.','..','.git') for x in name.split('/')):raise ValueError('invalidPath')
  return name
 def unlinked(path):
  # A regular leaf can have a junction parent; inspect from the volume root.
  observed=None
  for node in [*reversed(path.parents),path]:
   observed=os.lstat(node)
   if stat.S_ISLNK(observed.st_mode) or getattr(observed,'st_file_attributes',0)&stat.FILE_ATTRIBUTE_REPARSE_POINT:raise ValueError('linkedPath')
  return observed
 if not stat.S_ISDIR(unlinked(root).st_mode):raise ValueError('notDirectory')
 def read(name):
  p=root/valid_name(name)
  try:observed=unlinked(p)
  except FileNotFoundError as error:raise ValueError('notRegularFile:'+name) from error
  if not stat.S_ISREG(observed.st_mode):raise ValueError('notRegularFile:'+name)
  return p.read_bytes()
 def document(name):return json.loads(read(name))
 def rows(values):
  result={}
  for row in values:
   name=row['path']
   valid_name(name)
   if name.casefold() in {p.casefold() for p in result}:raise ValueError('duplicatePath')
   raw=read(name)
   if type(row['byteLength']) is not int or len(raw)!=row['byteLength'] or hashlib.sha256(raw).hexdigest()!=row['sha256']:raise ValueError('digestMismatch:'+name)
   result[name]=raw
  return result
 control='tools/release/build-inputs.json';spec=document(control)
 development_names={valid_name(r['path']) for r in spec.get('developmentFiles',[])}
 if development_names & {r['path'] for r in spec['files']}:raise ValueError('overlappingInventory')
 distribution=rows(spec['files']);development={} if distribution_only else rows(spec.get('developmentFiles',[]))
 if set(distribution)&set(development):raise ValueError('overlappingInventory')
 expected=set(distribution)|set(development)|{control};actual=set()
 for folder,dirs,files in os.walk(root,followlinks=False):
  if Path(folder)==root:dirs[:]=[d for d in dirs if d!='.git'];files=[f for f in files if f!='.git']
  for d in dirs:
   unlinked(Path(folder)/d)
  actual.update((Path(folder)/f).relative_to(root).as_posix() for f in files)
 if actual!=expected:raise ValueError('unexpectedInventory:'+str(sorted(actual^expected)))
 rights=document('licenses/original-files.json');rights_rows=rows([r for r in rights['files']+rights['thirdPartyNotices'] if not distribution_only or r['path'] not in development_names])
 if set(rights_rows)|set(rights['generatedMetadata'])!=expected:raise ValueError('rightsCoverage')
 package=document('package.json');version=read('VERSION').decode().strip()
 if package['packageVersion']!=version or spec['version']!=version:raise ValueError('versionMismatch')
 for r in package['files']:
  source=valid_name(r['source'])
  if source not in distribution:raise ValueError('payloadOutsideDistribution')
  raw=distribution[source]
  if len(raw)!=r['byteLength'] or hashlib.sha256(raw).hexdigest()!=r['sha256']:raise ValueError('payloadMismatch')
 # Validate the declared runtime binding, without importing or executing it.
 runtime_name='installers/codex-skills/current-user-runtime.json'
 if runtime_name not in distribution:raise ValueError('runtimeManifestMissing')
 runtime=document(runtime_name)
 if (type(runtime) is not dict or set(runtime)!={'schemaVersion','scope','entry','files'}
     or type(runtime['schemaVersion']) is not int or runtime['schemaVersion']!=1
     or runtime['scope']!='current-user' or type(runtime['files']) is not list
     or not 1<=len(runtime['files'])<=400
     or any(type(r) is not dict or set(r)!={'path','sha256','byteLength'} for r in runtime['files'])):
  raise ValueError('runtimeSchema')
 runtime_entry=valid_name(runtime['entry'])
 runtime_paths={valid_name(r['path']) for r in runtime['files']}
 if not runtime_paths<=set(distribution):raise ValueError('runtimeOutsideDistribution')
 runtime_rows=rows(runtime['files'])
 if runtime_entry not in runtime_rows:raise ValueError('runtimeEntryNotRegistered')
 pattern=re.compile(r'(?i)[A-Z]:[\\/]Users[\\/]|BEGIN (?:RSA |OPENSSH |EC )?PRIVATE KEY|gh[pousr]_[a-zA-Z0-9]{20,}');count=0
 for name in sorted(expected):
  text=read(name).decode('utf-8')
  if pattern.search(text):raise ValueError('privatePattern:'+name)
  if name.endswith('.py'):ast.parse(text,filename=name);count+=1
  if name.endswith('.md'):
   for link in re.findall(r'\[[^\]]*\]\(([^)]+)\)',text):
    if re.match(r'\w+://',link) or link.startswith('#'):continue
    target=((root/name).parent/link.split('#')[0]).resolve()
    if not target.is_relative_to(root.resolve()) or not target.is_file():raise ValueError('brokenLink:'+name+':'+link)
 return dict(version=version,mode='distribution' if distribution_only else 'development',distributionFiles=len(distribution)+1,developmentFiles=len(development),rightsRows=len(rights_rows),payloadFiles=len(package['files']),runtimeFiles=len(runtime_rows),runtimeEntryVerified=True,runtimeClosureVerified=False,pythonSyntaxFiles=count,privacyPatternHits=0,filesModified=False,compilerInvoked=False)
if __name__=='__main__':
 parser=argparse.ArgumentParser();parser.add_argument('--distribution',action='store_true');args=parser.parse_args()
 print(json.dumps(verify(Path(__file__).absolute().parents[2],args.distribution),indent=2))
