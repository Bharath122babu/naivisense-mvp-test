const test=require('node:test');const assert=require('node:assert/strict');
const {privateVideoUrl,parsePrivateVideoMetadata}=require('../dist-contracts/api/protectedVideo.js');
const id='a'.repeat(24),base='https://test.example/api/v1',uri='/api/v1/media/videos/0123456789abcdef0123456789abcdef.mp4';
test('protected videos accept only direct same-origin video paths',()=>{
 assert.equal(privateVideoUrl(base,uri),'https://test.example'+uri);
 for(const raw of ['https://attacker.example/m.mp4','//attacker.example/api/v1/media/videos/f.mp4',
   '/api/v1/media/documents/0123456789abcdef.mp4',uri+'?token=123',uri+'#frag',
   '/api/v1/media/videos/../documents/0123456789abcdef.mp4','/api/v1/media/videos/%2e%2e/m.mp4']){
   assert.throws(()=>privateVideoUrl(base,raw),raw);
 }
});
test('protected video identity must match server metadata',()=>{
 assert.equal(parsePrivateVideoMetadata(base,id,{_id:id,url:uri,title:' Session '}).title,'Session');
 assert.throws(()=>parsePrivateVideoMetadata(base,id,{_id:'b'.repeat(24),url:uri}));
 assert.throws(()=>parsePrivateVideoMetadata(base,'../../invalid',{_id:id,url:uri}));
});
