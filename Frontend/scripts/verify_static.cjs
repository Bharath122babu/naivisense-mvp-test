/** Source-only integrity check. Never substitutes for installed-platform builds. */
const fs = require('node:fs');
const path = require('node:path');
const { createRequire } = require('node:module');
const expoRequire = createRequire(path.join(__dirname, '../package.json'));
let ts;
try { ts = expoRequire('typescript'); } catch { ts = require('typescript'); }
const root = path.resolve(__dirname, '..');
const expo = root;

const out = path.join(root, 'dist-contracts'); fs.mkdirSync(out, { recursive: true });
const backend = JSON.parse(fs.readFileSync(path.join(__dirname, 'backend-routes.json'), 'utf8')).routers;
const checked = [];
const missingImports = [], syntaxErrors = [], missingRoutes = [], unmatchedAPIs = [];
const apiCalls = new Set(), frontendPaths = new Set();
const SKIP = new Set(['node_modules', 'dist', 'dist-contracts', '.expo']);
const readDir = dir => fs.readdirSync(dir, { withFileTypes: true }).flatMap(d => d.isDirectory()
  ? SKIP.has(d.name) ? [] : readDir(path.join(dir, d.name)) : [path.join(dir, d.name)]);
const files = readDir(expo).filter(f => /\.(ts|tsx)$/.test(f) && !f.includes('dist-contracts'));
const sourceRoutes = new Set(readDir(path.join(expo, 'app')).filter(f=>f.endsWith('.tsx'))
  .map(f => f.slice(path.join(expo,'app').length).replace(/\\/g, '/').replace(/\.tsx$/, '')));
const usableApi = new Set(backend.map(row => {
  const prefix = row.declared_prefix === '<see main.py>' ? '' : row.declared_prefix;
  return ('/' + prefix.replace(/^\//,'') + '/' + row.relative_path.replace(/^\//,'')).replace(/\/+/g,'/').replace(/\/$/, '') || '/';
}));
const pathPattern = template => new RegExp('^' + template.replace(/\{[^}]+\}/g, '[^/]+') + '$');
const backendPatterns = [...usableApi].map(p=>[p,pathPattern(p)]);
function moduleExists(file, spec) {
  const loc=path.resolve(path.dirname(file), spec);
  return [loc, loc+'.ts', loc+'.tsx', loc+'.js', loc+'.json', path.join(loc,'index.ts'), path.join(loc,'index.tsx')]
    .some(candidate=>fs.existsSync(candidate) && fs.statSync(candidate).isFile());
}
function scriptString(n) {
  if (ts.isStringLiteral(n) || ts.isNoSubstitutionTemplateLiteral(n)) return n.text;
  if (ts.isTemplateExpression(n)) return n.head.text + n.templateSpans.map(span=>'{parameter}'+span.literal.text).join('');
  return null;
}
function walk(node, file) {
  if ((ts.isImportDeclaration(node) || ts.isExportDeclaration(node)) && node.moduleSpecifier &&
      ts.isStringLiteral(node.moduleSpecifier)) {
    const spec=node.moduleSpecifier.text;
    if (spec.startsWith('.') && !moduleExists(file,spec)) missingImports.push(`${path.relative(root,file)} -> ${spec}`);
  }
  if (ts.isCallExpression(node)) {
    if (ts.isIdentifier(node.expression) && node.expression.text==='require') {
      const spec=node.arguments[0] && scriptString(node.arguments[0]);
      if (spec?.startsWith('.') && !moduleExists(file,spec)) missingImports.push(`${path.relative(root,file)} -> ${spec}`);
    }
    if (ts.isPropertyAccessExpression(node.expression)) {
      const object=node.expression.expression, method=node.expression.name.text;
      if (ts.isIdentifier(object) && object.text==='api' && ['get','post','patch','put','delete','request'].includes(method)) {
        const arg=node.arguments[method==='request'?1:0];
        const uri=arg && scriptString(arg);
        if (uri) apiCalls.add(uri);
      }
      if (ts.isIdentifier(object) && object.text==='router' && ['push','replace'].includes(method)) {
        const href=node.arguments[0];
        const uri=href && (scriptString(href) || (ts.isObjectLiteralExpression(href) ?
          scriptString(href.properties.find(p=>ts.isPropertyAssignment(p)&&p.name.getText()==='pathname')?.initializer ?? href) : null));
        if (uri?.startsWith('/')) frontendPaths.add(uri);
      }
    }
  }
  ts.forEachChild(node, child=>walk(child,file));
}
for (const file of files) {
  const text=fs.readFileSync(file,'utf8');
  const parsed=ts.createSourceFile(file,text,ts.ScriptTarget.Latest,true,file.endsWith('.tsx')?ts.ScriptKind.TSX:ts.ScriptKind.TS);
  if (parsed.parseDiagnostics?.length) syntaxErrors.push(...parsed.parseDiagnostics.map(e=>`${path.relative(root,file)}:${e.start} ${ts.flattenDiagnosticMessageText(e.messageText,' ')}`));
  walk(parsed,file); checked.push(path.relative(root,file));
}
for (const target of frontendPaths) {
  const candidate=target==='/'?'/index':target.replace(/\/$/,'');
  if (![candidate,candidate+'/index'].some(x=>sourceRoutes.has(x))) missingRoutes.push(target);
}
for (const uri of apiCalls) if (!backendPatterns.some(([_,regex])=>regex.test(uri))) unmatchedAPIs.push(uri);
const outcome={
  stage:'static_only', checkedSourceModules:checked.length, sourceRoutes:sourceRoutes.size,
  apiCallPaths:apiCalls.size, backendRouteDecorators:backend.length, routeNavigationReferences:frontendPaths.size,
  missingImports, syntaxErrors, missingRoutes, unmatchedAPIs,
  warning:'No npm install, Android/iOS build, emulator, actual API contract test, media/permission test or screenshot comparison performed.'
};
fs.writeFileSync(path.join(out,'static-verification.json'),JSON.stringify(outcome,null,2));
console.log(JSON.stringify(outcome,null,2));
if (missingImports.length||syntaxErrors.length||missingRoutes.length||unmatchedAPIs.length) process.exit(1);
