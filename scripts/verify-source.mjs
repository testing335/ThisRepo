import {readFileSync,existsSync,readdirSync} from 'node:fs';
import {join,dirname,relative,resolve} from 'node:path';
import {spawnSync} from 'node:child_process';
const root=resolve(import.meta.dirname,'..');
function files(path){return readdirSync(path,{withFileTypes:true}).flatMap(e=>e.isDirectory()?files(join(path,e.name)):[join(path,e.name)]);}
const problems=[];const fail=s=>problems.push(s);
const sql=files(join(root,'database')).filter(p=>p.endsWith('.sql')).map(p=>readFileSync(p,'utf8')).join('\n');
const actions=new Set([...sql.matchAll(/when\s+((?:'[^']+'\s*,?\s*)+)then/gi)].flatMap(m=>[...m[1].matchAll(/'([^']+)'/g)].map(x=>x[1])));
const dart=files(join(root,'app/lib')).filter(p=>p.endsWith('.dart'));
for(const file of dart){
  const source=readFileSync(file,'utf8');
  for(const match of source.matchAll(/import\s+'([^']+)'/g))if(!match[1].includes(':')&&!existsSync(resolve(dirname(file),match[1])))fail(`Missing Dart import: ${file}: ${match[1]}`);
  for(const match of source.matchAll(/(?:api\.(?:read|command)|action:)\s*(?:\(\s*)?'([a-z_]+)'/g))if(!actions.has(match[1]))fail(`Undefined backend action: ${file}: ${match[1]}`);
  checkDartDelimiters(source,file);
}
for(const asset of ['parking-charging-hero.jpg','terms.txt','privacy.txt'])if(!existsSync(join(root,'app/assets',asset)))fail(`Missing asset: ${asset}`);
const tests=files(join(root,'backend/test')).filter(p=>p.endsWith('.test.js'));if(tests.length<2)fail('The Node test suite is missing; zero tests must not count as success.');
for(const file of files(join(root,'backend/functions')).filter(p=>/\.(js|ts)$/.test(p))){const args=file.endsWith('.ts')?['--experimental-strip-types','--check',file]:['--check',file];const result=spawnSync(process.execPath,args,{encoding:'utf8'});if(result.status!==0)fail(`Edge syntax: ${file}\n${result.stderr}`);}
for(const file of files(join(root,'scripts')).filter(p=>p.endsWith('.sh'))){const rel=relative(root,file).replaceAll('\\','/');const result=spawnSync('bash',['-n',rel],{cwd:root,encoding:'utf8'});if(result.status!==0)fail(`Shell syntax: ${file}\n${result.stderr}`);}
const register=JSON.parse(readFileSync(join(root,'docs/requirements-register.json'),'utf8'));if(register.functional.length!==60||register.non_functional.length!==24)fail('Requirement register is incomplete.');
const coverage=JSON.parse(readFileSync(join(root,'docs/requirement-coverage.json'),'utf8'));
const requiredIds=new Set([...register.functional,...register.non_functional].map(r=>r.id));
if(coverage.requirements.length!==84||new Set(coverage.requirements.map(r=>r.id)).size!==84)fail('Requirement coverage must contain all 84 unique requirements.');
for(const requirement of coverage.requirements){if(!requiredIds.has(requirement.id))fail(`Unexpected requirement: ${requirement.id}`);for(const path of requirement.sources)if(!existsSync(join(root,path)))fail(`Missing coverage reference: ${requirement.id}: ${path}`);}
if(problems.length){console.error(problems.join('\n'));process.exitCode=1;}else console.log(`Source checks passed: ${dart.length} Dart files, ${tests.length} test files, local imports, RPC action references, Edge JS syntax, shell syntax and required assets. These checks do not replace Flutter analysis, SQL execution or device tests.`);

function checkDartDelimiters(s,file){
  let i=0;const line=p=>1+s.slice(0,p).split('\n').length-1;
  function string(raw=false){const q=s[i],triple=s.slice(i,i+3)===q.repeat(3),end=triple?q.repeat(3):q;const begin=i;i+=end.length;
    while(i<s.length){if(s.slice(i,i+end.length)===end){i+=end.length;return;}if(!raw&&s[i]==='\\'){i+=2;continue;}if(!raw&&s.slice(i,i+2)==='${'){i+=2;code('}');continue;}i++;}fail(`Unterminated Dart string: ${file}:${line(begin)}`);
  }
  function code(end=null){const stack=[];while(i<s.length){
    if(s.slice(i,i+2)==='//'){i=s.indexOf('\n',i);if(i<0)i=s.length;continue;}
    if(s.slice(i,i+2)==='/*'){let depth=1;i+=2;while(i<s.length&&depth){if(s.slice(i,i+2)==='/*'){depth++;i+=2;}else if(s.slice(i,i+2)==='*/'){depth--;i+=2;}else i++;}if(depth)fail(`Unterminated Dart comment: ${file}`);continue;}
    if(s[i]==='r'&&['"',"'"].includes(s[i+1])){i++;string(true);continue;}
    if(['"',"'"].includes(s[i])){string();continue;}
    const ch=s[i];if(ch===end&&stack.length===0){i++;return;}
    if('([{'.includes(ch))stack.push({ch,pos:i});
    else if(')]}'.includes(ch)){const last=stack.pop();if(!last||'([{'.indexOf(last.ch)!==')]}'.indexOf(ch)){fail(`Mismatched Dart delimiter: ${file}:${line(i)} at ${i}: expected close of ${last?.ch} at ${last?.pos}, found ${ch}; context ${s.slice(Math.max(0,i-100),i+20)}`);return;}}
    i++;
  }if(stack.length||end)fail(`Unclosed Dart delimiter: ${file}:${line(stack.at(-1)?.pos??i)}`);}
  code();
}
