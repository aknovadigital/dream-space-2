(async()=>{
const $=s=>document.querySelector(s), status=$('#status'), run=$('#run'), log=$('#log');
const show=(label,message)=>{const li=document.createElement('li');li.className=label.toLowerCase();li.textContent=label+' · '+message;log.append(li)};
const pub='ds-v2-public-media',priv='ds-v2-property-media';
if(!['localhost','127.0.0.1','[::1]'].includes(location.hostname)){status.textContent='Start a local server and open this page on localhost.';return}
try{
const db=window.supabase.createClient(DS_CONFIG.supabaseUrl,DS_CONFIG.supabaseAnonKey,{auth:{storageKey:'dream-space-auth'}});
$('#logout').onclick=async e=>{e.preventDefault();await db.auth.signOut({scope:'local'});location.replace('index.html')};
const {data:{user}}=await db.auth.getUser();
if(!user){status.textContent='Sign in first using Website login below.';return}
const {data:profile}=await db.from('ds_v2_profiles').select('role,active').eq('id',user.id).maybeSingle();
if(!profile?.active||!['broker','team_member','super_admin'].includes(profile.role))throw Error();
const broker=profile.role==='broker';
status.textContent=broker?'Signed in as broker. Read-only checks.':'Signed in as staff. Keep this tab open until cleanup finishes.';
async function view(bucket,path){
 const r=await window.dsMedia(db,bucket).createSignedUrl(path);
 if(r.error)throw r.error;
 const u=new URL(r.data.signedUrl);
 if(u.hostname!=='d0a6adad0f9ebfb59eada0da468a519b.r2.cloudflarestorage.com'||u.pathname!=='/dream-space-media/'+bucket+'/'+path)throw Error();
 const img=new Image();img.src=u.href;await img.decode();
}
async function sample(bucket){
 const service=window.dsMedia(db,bucket);
 const path=crypto.randomUUID()+'/'+crypto.randomUUID()+'.png';
 const bytes=Uint8Array.from(atob('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII='),c=>c.charCodeAt(0));
 const file=new Blob([bytes],{type:'image/png'});
 const put=await service.upload(path,file);
 if(put.error){show('FAIL',bucket+' upload not confirmed. Check for a leftover at '+path);return}
 try{
 await view(bucket,path);
 const d=await service.download(path);
 if(d.error||d.data.size!==bytes.length||!new Uint8Array(await d.data.arrayBuffer()).every((v,i)=>v===bytes[i]))throw Error();
 show('PASS',bucket+' upload, display and exact download');
 }catch{show('FAIL',bucket+' display or download')}
 finally{
 const deleted=await service.remove([path]);
 const after=await service.download(path);
 if(deleted.error||!after.error?.message.includes('(404)'))show('FAIL','Check cleanup of '+bucket+'/'+path);
 else show('PASS',bucket+' temporary image removed');
 }
}
run.disabled=false;
run.onclick=async()=>{
 run.disabled=true;log.replaceChildren();status.textContent='Running checks. Keep this tab open.';
 try{
 const {data:rows,error}=await db.from('ds_v2_properties').select('media,availability').in('availability',['available','under_offer']).limit(100);
 if(error)show('FAIL','Inventory read');
 for(const bucket of [pub,priv]){
 const item=(rows||[]).flatMap(row=>Array.isArray(row.media)?row.media:[]).find(m=>m?.path&&(m.bucket||priv)===bucket&&m.mime_type?.startsWith('image/'));
 if(!item)show('SKIP','No accessible '+bucket+' image in active inventory');
 else try{await view(bucket,item.path);show('PASS',bucket+' existing image displayed')}catch{show('FAIL',bucket+' existing image display')}
 if(!broker)await sample(bucket);
 }
 if(broker)show('SKIP','Broker submission and approval require a dedicated test listing.');
 }catch{show('FAIL','Check interrupted. Review any cleanup notices.')}
 finally{run.disabled=false;status.textContent='Checks finished. Review each result below.'}
};
}catch{status.textContent='Unable to confirm your account. Return to the website and sign in again.'}
})();