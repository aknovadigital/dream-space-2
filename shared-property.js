(()=> {
  const cfg=window.DS_CONFIG||{};
  const root=document.getElementById("shareRoot");
  const esc=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
  const money=v=>v===null||v===undefined||v===""?"Price on request":new Intl.NumberFormat("en-IN",{style:"currency",currency:"INR",maximumFractionDigits:0}).format(Number(v));
  const fail=message=>{root.className="share-state";root.innerHTML='<div><p class="share-kicker">DREAM SPACE</p><h1>Property unavailable</h1><p>'+esc(message||"This private property link is invalid, expired or has been revoked.")+'</p><p>Please contact the broker who shared this link.</p></div>'};
  const token=new URLSearchParams(location.search).get("token")||"";
  if(!/^[a-f0-9]{32}$/i.test(token)){fail();return}
  if(!window.supabase||!cfg.supabaseUrl||!cfg.supabaseAnonKey){fail("The property preview could not be loaded. Please try again later.");return}
  const db=window.supabase.createClient(cfg.supabaseUrl,cfg.supabaseAnonKey);
  const fmtDate=v=>{const d=new Date(v);return Number.isNaN(d.getTime())?"":d.toLocaleDateString("en-IN",{day:"numeric",month:"short",year:"numeric"})};
  const phoneDigits=v=>String(v||"").replace(/\\D/g,"");
  function render(data){
    const p=data.property||{},media=Array.isArray(p.media)?p.media:[],photos=media.filter(m=>m&&m.url),broker=p.broker||{},phone=phoneDigits(broker.phone);
    const wa=phone?"https://wa.me/"+phone+"?text="+encodeURIComponent("Hello "+(broker.name||"")+", I am interested in "+(p.title||"this property")+" shared on Dream Space."):"";
    let active=0;
    root.className="share-wrap";
    root.innerHTML='<p class="share-kicker">PRIVATE PROPERTY PREVIEW</p><h1 class="share-title">'+esc(p.title||"Property")+'</h1><p class="share-location">'+esc(p.location||"Goa")+'</p><div class="share-price">'+money(p.price)+'</div>'+
      '<div class="share-gallery"><div class="share-main" id="shareMain">'+(photos.length?(String(photos[0].type||"").startsWith("video/")?'<video controls playsinline src="'+esc(photos[0].url)+'"></video>':'<img src="'+esc(photos[0].url)+'" alt="'+esc(p.title||"Property photo")+'">'):'<span>No property photos available</span>')+'</div>'+
      (photos.length>1?'<div class="share-thumbs" id="shareThumbs">'+photos.map((m,i)=>'<button type="button" data-photo="'+i+'" aria-label="View photo '+(i+1)+'">'+(String(m.type||"").startsWith("video/")?'<span>VIDEO</span>':'<img loading="lazy" src="'+esc(m.url)+'" alt="">')+'</button>').join("")+'</div>':'')+
      '</div><div class="share-content"><div><section class="share-card"><h2>Property overview</h2><div class="share-specs">'+[
        ["Property type",p.property_type],["Listing",String(p.listing_type||"").replaceAll("_"," ")],["Bedrooms",p.bedrooms??"—"],["Bathrooms",p.bathrooms??"—"],["Built-up area",p.built_up_area?(p.built_up_area+" "+(p.area_unit||"")):"—"],["Availability",String(p.availability||"").replaceAll("_"," ")]
      ].map(x=>'<div class="share-spec"><small>'+esc(x[0])+'</small><b>'+esc(x[1]??"—")+'</b></div>').join("")+'</div></section>'+
      '<section class="share-card" style="margin-top:14px"><h2>Description</h2><p class="share-description">'+esc(p.description||"Details available on request.")+'</p></section>'+
      (Array.isArray(p.features)&&p.features.length?'<section class="share-card" style="margin-top:14px"><h2>Features & amenities</h2><ul class="share-features">'+p.features.filter(x=>typeof x==="string").map(x=>'<li>'+esc(x)+'</li>').join("")+'</ul></section>':'')+
      '</div><aside class="share-card"><h2>Contact broker</h2><p class="share-broker">'+esc(broker.name||"Dream Space Broker")+'<br>Dream Space Goa</p><div class="share-contact">'+(phone?'<a href="tel:'+esc(phone)+'" class="share-enquire">Call broker</a><a class="share-whatsapp" href="'+esc(wa)+'" target="_blank" rel="noopener noreferrer">Enquire on WhatsApp</a>':'<p class="share-message">Contact details are available on request.</p>')+'</div><p class="share-message" style="margin-top:18px">This is a privately shared property preview. Link valid until '+esc(fmtDate(p.expires_at))+'.</p></aside></div>';
    const main=document.getElementById("shareMain");
    document.querySelectorAll("[data-photo]").forEach(b=>b.addEventListener("click",()=>{active=Number(b.dataset.photo);const m=photos[active];main.innerHTML=String(m.type||"").startsWith("video/")?'<video controls playsinline src="'+esc(m.url)+'"></video>':'<img src="'+esc(m.url)+'" alt="'+esc(p.title||"Property photo")+'">';document.querySelectorAll("[data-photo]").forEach((x,i)=>x.style.borderColor=i===active?"var(--share-gold)":"var(--share-line)")})); 
  }
  (async()=>{try{const {data,error}=await db.functions.invoke("get-shared-property",{body:{token}});if(error||data?.error||!data?.property){fail(data?.error||"This private property link is invalid, expired or unavailable.");return}render(data)}catch(e){fail("The property preview could not be loaded. Please try again later.")}})();
})();