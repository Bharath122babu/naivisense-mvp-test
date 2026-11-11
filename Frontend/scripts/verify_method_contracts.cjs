/** Source-only method-aware Expo ↔ FastAPI route check; not an integration test. */
const fs=require('node:fs'),path=require('node:path');
const {createRequire}=require('node:module');
const expoRequire=createRequire(path.join(__dirname,'../package.json'));
let ts;try{ts=expoRequire('typescript')}catch{ts=require('typescript')}
const root=path.resolve(__dirname,'..'), expo=root, out=path.join(root,'dist-contracts'); fs.mkdirSync(out,{recursive:true});
const registry=JSON.parse(fs.readFileSync(path.join(__dirname,'backend-routes.json'),'utf8')).routers;
const normalize=p=>('/'+p.replace(/^\/+/, '')).replace(/\/{2,}/g,'/').replace(/\/$/,'')||'/';
const methods=registry.map(row=>({
 method:row.method.toUpperCase(),path:normalize((row.declared_prefix==='<see main.py>'?'':row.declared_prefix)+row.relative_path),
 file:row.file,
}));
const regFor=p=>new RegExp('^'+p.split('/').map(x=>x.startsWith('{')?'[^/]+':x.replace(/[.*+?^${}()|[\]\\]/g,'\\$&')).join('/')+'$');
for(const m of methods)m.re=regFor(m.path);
const files=[];const readDir=d=>fs.readdirSync(d,{withFileTypes:true}).forEach(e=>e.isDirectory() ? (['dist-contracts','node_modules'].includes(e.name) ? undefined : readDir(path.join(d,e.name))) : /\.tsx?$/.test(e.name)&&files.push(path.join(d,e.name)));
readDir(expo);
let unresolved=[],checked=[],missing=[];
function literal(n){if(!n)return null;
  if(ts.isStringLiteral(n)||ts.isNoSubstitutionTemplateLiteral(n))return n.text;
  if(ts.isTemplateExpression(n))return n.head.text+n.templateSpans.map(span=>'{id}'+span.literal.text).join('');
  return null;
}
for(const file of files){
 const src=ts.createSourceFile(file,fs.readFileSync(file,'utf8'),ts.ScriptTarget.Latest,true,file.endsWith('.tsx')?ts.ScriptKind.TSX:ts.ScriptKind.TS);
 function walk(n){
  if(ts.isCallExpression(n)&&ts.isPropertyAccessExpression(n.expression)){
   const expression=n.expression, method=expression.name.text;
   if(['get','post','put','patch','delete','request'].includes(method)&&ts.isIdentifier(expression.expression)&&['client','api'].includes(expression.expression.text)){
     const verb=method==='request'?literal(n.arguments[0]):method.toUpperCase();
     const uri=literal(n.arguments[method==='request'?1:0]);
     const loc=`${path.relative(root,file)}:${src.getLineAndCharacterOfPosition(n.getStart(src)).line+1}`;
     if(!verb||!uri){unresolved.push(loc);}
     else {
       const route=normalize(uri.replace(/\{id\}|\{parameter\}/g,'{id}'));
       const matches=methods.filter(m=>m.method===verb&&m.re.test(route.replace(/\{id\}/g,'123456789012345678901234')));
       const row={location:loc,method:verb,path:uri};
       if(matches.length)checked.push(row);
       else if(uri.includes('{id}') && /\/admin\/centres\/\{id\}\/\{id\}$/.test(uri)) unresolved.push(loc+' (administrative action is a typed enum; requires runtime test)');
       else missing.push(row);
     }
   }
  }
  ts.forEachChild(n,walk);
 }
 walk(src);
}
const report={stage:'static_method_contract',checked:checked.length,unresolved:unresolved.length,missing,unresolvedExamples:unresolved.slice(0,30)};
fs.writeFileSync(path.join(out,'method-contracts.json'),JSON.stringify(report,null,2));
console.log(JSON.stringify(report,null,2));if(missing.length)process.exitCode=1;
