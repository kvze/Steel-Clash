import fs from 'node:fs/promises';
import path from 'node:path';
import {pathToFileURL} from 'node:url';
const root='C:/Projects/Steel-Clash';
const runtime='C:/Program Files/WindowsApps/OpenAI.CodexPrimaryRuntime.v26-1215-218-0_26.1215.218.0_x64__3k8sg7r9htsxt/dependencies';
process.env.RUNTIME_NODE_MODULES=runtime+'/node/node_modules';
const {Presentation,PresentationFile,FileBlob}=await import(pathToFileURL(runtime+'/node/node_modules/@oai/artifact-tool/dist/artifact_tool.mjs').href);
const proto=JSON.parse(await fs.readFile(root+'/.presentation-build/export-snapshot.json','utf8'));
const p=Presentation.load(proto);
const mapping={0:['hero'],1:['sandbox_arena'],3:['destruction'],4:['training','preparation'],5:['arena'],6:['lineup'],8:['detail']};
for(const [index,names] of Object.entries(mapping)){
  const slide=p.slides.getItem(Number(index));
  if(slide.images.items.length!==names.length)throw Error('Image count differs on slide '+index);
  for(let i=0;i<names.length;i++){
    const bytes=await fs.readFile(root+'/.presentation-build/assets/'+names[i]+'.png');
    slide.images.items[i].replace({blob:bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength),contentType:'image/png'});
  }
}
const candidate=root+'/.presentation-build/candidate.pptx';
await(await PresentationFile.exportPptx(p)).save(candidate);
console.log('Exported',candidate);
const skill='C:/Users/egor1/.codex/plugins/cache/openai-primary-runtime/presentations/26.1216.11921/skills/presentations';
const {finalizePresentation}=await import(pathToFileURL(skill+'/container_tools/artifact_tool_utils.mjs').href);
await fs.mkdir(root+'/presentation',{recursive:true});
try{
const result=await finalizePresentation({workspaceDir:root,candidatePath:candidate,finalPath:root+'/presentation/Steel-Clash-PowerPoint.pptx',pythonExecutable:runtime+'/python/python.exe',integrityValidatorPath:skill+'/container_tools/inspect_presentation_package_integrity.py',layoutValidatorPath:skill+'/container_tools/inspect_presentation_layout_geometry.py',layoutArgs:['--expected-slide-size-emu','12192000,6858000','--validate-bullet-geometry','--require-native-table-slide','3'],requiredNativeTableOwnerSlides:[3],explicitTotalSlideCount:9,fontPolicy:{basis:'design',families:['Arial']},verifyArtifactToolImport:true,receiptPath:root+'/.presentation-build/pptx-validation-embedded.json'});
console.log(JSON.stringify(result));
}catch(error){console.error(error);if(error.report)console.error(JSON.stringify(error.report));process.exitCode=1;}
const imported=await PresentationFile.importPptx(await FileBlob.load(candidate));
await fs.mkdir(root+'/.presentation-build/pptx-review',{recursive:true});
for(const [i,s]of imported.slides.items.entries()){
  const png=await imported.export({slide:s,format:'png',scale:1});
  await fs.writeFile(root+'/.presentation-build/pptx-review/slide-'+(i+1)+'.png',new Uint8Array(await png.arrayBuffer()));
}
console.log('Reopened and rendered',imported.slides.items.length,'slides');


