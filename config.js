// Dream Space Goa V2 — browser-safe Supabase configuration
// This file uses the project's publishable key. Never put a secret/service-role key here.
window.DS_CONFIG = {
  supabaseUrl: "https://kctgrsqxkflbqihctmor.supabase.co",
  supabaseAnonKey: "sb_publishable_s0xjRSwmgD-dhcqOh9CbWw_rXxdnXzW"
};

// Public anon JWT for the Edge Functions gateway. No R2 credentials in the browser.
window.dsMedia = (client, bucket) => {
  const isPublic = bucket === 'ds-v2-public-media';
  async function call(action, path, file, paths) {
    const anonymous = isPublic && action === 'sign';
    const jwt = anonymous ? 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImtjdGdyc3F4a2ZsYnFpaGN0bW9yIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTMzNDczNDYsImV4cCI6MjEwODkyMzM0Nn0.H9AZIYdE8ppS9K0FhN8cdSBAec2Wy8uuZpN-LlttVD4' : (await client.auth.getSession()).data.session?.access_token;
    if (!jwt) throw Error('Sign in again to access media.');
    const query = new URLSearchParams({action,bucket,path:path||''});
    const res = await fetch(window.DS_CONFIG.supabaseUrl+'/functions/v1/ds-v2-r2-media?'+query,{
      method:'POST', signal:anonymous && typeof AbortSignal.timeout==='function' ? AbortSignal.timeout(8000) : undefined,
      headers:{authorization:'Bearer '+jwt,apikey:window.DS_CONFIG.supabaseAnonKey,
      'content-type':file ? file.type : 'application/json'},
      body:file||JSON.stringify({paths})
    });
    if (!res.ok) throw Error('Media '+action+' failed ('+res.status+').');
    return action==='download' ? res.blob() : res.json();
  }
  async function signMany(paths) {
    const urls=[];
    for(let i=0;i<paths.length;i+=60) {
      const batch=paths.slice(i,i+60);
      try {
        const result=await call('sign',null,null,batch);
        if(!Array.isArray(result.urls)||result.urls.length!==batch.length)throw Error('Incomplete media response.');
        urls.push(...result.urls);
      } catch(error) {
        // Keep public listings usable during the migration while originals are retained.
        // Never construct a public fallback for staff or broker files.
        if(!isPublic)throw error;
        for(const path of batch)urls.push(client.storage.from(bucket).getPublicUrl(path).data.publicUrl);
      }
    }
    return urls;
  }
  async function result(work) {
    try {return {data:await work(),error:null}} catch(error){return {data:null,error}}
  }
  return {
    signMany,
    createSignedUrl:path=>result(async()=>({signedUrl:(await signMany([path]))[0]})),
    download:path=>result(()=>call('download',path)),
    upload:(path,file,options={})=>result(()=>call('upload',path,
      options.contentType && (!file.type || file.type==='application/octet-stream')
        ? file.slice(0,file.size,options.contentType) : file)),
    remove:paths=>result(()=>Promise.all(paths.map(path=>call('remove',path))))
  };
};
