(()=>{const cfg=window.VAYGO_SUPABASE_CONFIG;const root=document.querySelector('[data-partner-type]');if(!cfg||!window.supabase||!root)return;const type=root.dataset.partnerType;const partnerType=type==='hotel'?'hotel':'service_provider';const expectedRole=type==='hotel'?'hotel_partner':'service_provider';const label=type==='hotel'?'Hotel':'Service Provider';const db=window.supabase.createClient(cfg.url,cfg.anonKey);const $=id=>document.getElementById(id);let user=null,partner=null,editing=null,productRows=[];const msg=(id,s)=>$(id).textContent=s;const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));function slug(s){return String(s).toLowerCase().trim().replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'')}
$('login-form').addEventListener('submit',async e=>{e.preventDefault();msg('login-message','Signing in…');const {data,error}=await db.auth.signInWithPassword({email:$('email').value.trim(),password:$('password').value});if(error){msg('login-message',error.message);return}user=data.user;await loadAccess()});
async function loadAccess(){const {data:role,error:re}=await db.from('user_roles').select('role').eq('user_id',user.id).maybeSingle();if(re||role?.role!==expectedRole){await db.auth.signOut();msg('login-message','This account is not authorized for the '+label+' portal.');return}const {data:members,error}=await db.from('partner_members').select('partner_id,partner_accounts(id,partner_type,business_name,status)').eq('user_id',user.id).eq('is_active',true);if(error||!members?.length){await db.auth.signOut();msg('login-message','No partner account is assigned to this login. Please contact VAYGO.');return}const valid=members.filter(m=>m.partner_accounts?.partner_type===partnerType&&m.partner_accounts?.status==='active');if(!valid.length){await db.auth.signOut();msg('login-message','Your '+label+' account is not active yet. Please contact VAYGO.');return}partner=valid[0].partner_accounts;$('login-panel').hidden=true;$('workspace').hidden=false;$('partner-name').textContent=partner.business_name;$('partner-type-label').textContent=label+' portal';await loadProducts();await loadBookings();await loadAvailability()}
$('logout').onclick=async()=>{await db.auth.signOut();location.reload()};document.querySelectorAll('[data-view]').forEach(b=>b.onclick=()=>{document.querySelectorAll('[data-view]').forEach(x=>x.classList.toggle('active',x===b));$('products-view').hidden=b.dataset.view!=='products';$('bookings-view').hidden=b.dataset.view!=='bookings';$('availability-view').hidden=b.dataset.view!=='availability';if(b.dataset.view==='availability')loadAvailability()});
function productTypeOptions(){return type==='hotel'?[['stay','Hotel / Accommodation']]:[['tour','Tour / Activity'],['transfer','Transfer'],['car_rental','Car rental']]}
function resetForm(){editing=null;$('product-form').reset();$('product-id').value='';$('product-form-title').textContent='Add listing';$('product-form-wrap').hidden=true}
$('new-product').onclick=()=>{resetForm();$('product-form-wrap').hidden=false};$('cancel-product').onclick=resetForm;
async function loadProducts(){const box=$('products-list');box.innerHTML='<p class="muted">Loading…</p>';const {data,error}=await db.from('products').select('id,title,type,location,price,currency,inventory_count,is_published,description').eq('partner_id',partner.id).order('created_at',{ascending:false});if(error){box.textContent=error.message;return}productRows=data||[];populateAvailabilityProducts();if(!data?.length){box.innerHTML='<div class="empty">No listings yet. Add your first '+(type==='hotel'?'hotel or accommodation':'service')+' to submit it for VAYGO review.</div>';return}box.innerHTML=data.map(p=>'<article class="item"><div><strong>'+esc(p.title)+'</strong><p>'+esc(p.location||'Location not set')+' · '+esc(p.type)+' · '+esc(p.price)+' '+esc(p.currency)+'</p><span class="tag">'+(p.is_published?'Published':'Pending VAYGO review')+'</span></div><button class="btn secondary" data-edit="'+esc(p.id)+'">Edit</button></article>').join('');box.querySelectorAll('[data-edit]').forEach(b=>b.onclick=()=>editProduct(data.find(p=>p.id===b.dataset.edit)))}
function editProduct(p){editing=p.id;$('product-id').value=p.id;$('product-form-title').textContent='Edit listing';$('p-title').value=p.title;$('p-type').value=p.type;$('p-location').value=p.location||'';$('p-price').value=p.price;$('p-currency').value=p.currency||'USD';$('p-inventory').value=p.inventory_count??'';$('p-description').value=p.description||'';$('product-form-wrap').hidden=false}
$('product-form').addEventListener('submit',async e=>{e.preventDefault();const payload={partner_id:partner.id,title:$('p-title').value.trim(),slug:slug($('p-title').value)+'-'+(editing?editing.slice(0,6):crypto.randomUUID().slice(0,6)),type:$('p-type').value,location:$('p-location').value.trim(),price:Number($('p-price').value),currency:$('p-currency').value.trim().toUpperCase(),inventory_count:$('p-inventory').value===''?null:Number($('p-inventory').value),description:$('p-description').value.trim(),is_published:false};msg('product-message','Saving…');const result=editing?await db.from('products').update(payload).eq('id',editing):await db.from('products').insert(payload);if(result.error){msg('product-message',result.error.message);return}msg('product-message','Saved. VAYGO must review and publish listing changes.');resetForm();await loadProducts()});

function localDate(d){return d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0')}\nfunction populateAvailabilityProducts(){
 const sel=$('availability-product');if(!sel)return;sel.innerHTML=productRows.map(p=>'<option value="'+esc(p.id)+'">'+esc(p.title)+'</option>').join('');
}
async function loadRoomTypes(){
 const productId=$('availability-product').value;
 const sel=$('availability-room-type');if(!sel)return;
 const {data,error}=await db.from('hotel_room_types').select('id,name,max_occupancy,base_price,currency,total_rooms,is_active').eq('product_id',productId).order('name');
 if(error){$('room-types-list').textContent=error.message;return}
 sel.innerHTML=(data||[]).filter(x=>x.is_active).map(x=>'<option value="'+esc(x.id)+'">'+esc(x.name)+' · '+esc(x.base_price)+' '+esc(x.currency)+'</option>').join('');
 $('room-types-list').innerHTML=(data||[]).map(x=>'<article class="item"><div><strong>'+esc(x.name)+'</strong><p>'+esc(x.max_occupancy)+' guests · '+esc(x.total_rooms)+' rooms · '+esc(x.base_price)+' '+esc(x.currency)+'</p></div><span class="tag">'+(x.is_active?'Active':'Inactive')+'</span></article>').join('')||'<div class="empty">Add your first room type.</div>';
}
async function loadAvailability(){
 if(!productRows.length)return;
 const productId=$('availability-product').value||productRows[0].id;
 $('availability-product').value=productId;
 $('hotel-room-controls').hidden=type!=='hotel';
 $('availability-room-type-wrap').hidden=type!=='hotel';
 if(type==='hotel'){
  await loadRoomTypes();
  const roomId=$('availability-room-type').value;
  if(!roomId){$('availability-list').innerHTML='<div class="empty">Create a room type before adding daily availability.</div>';return}
  const {data,error}=await db.from('hotel_room_inventory').select('stay_date,available_rooms,price_override,is_closed,min_stay').eq('room_type_id',roomId).gte('stay_date',localDate(new Date())).order('stay_date').limit(45);
  if(error){$('availability-list').textContent=error.message;return}
  $('availability-list').innerHTML=(data||[]).map(x=>'<article class="item"><div><strong>'+esc(x.stay_date)+'</strong><p>'+esc(x.available_rooms)+' rooms · '+(x.price_override==null?'Base rate':esc(x.price_override)+' override')+' · Min stay '+esc(x.min_stay)+'</p></div><span class="tag">'+(x.is_closed?'Closed':'Open')+'</span></article>').join('')||'<div class="empty">No future dates configured yet.</div>';
 }else{
  const {data,error}=await db.from('provider_availability').select('service_date,available_units,price_override,is_closed,note').eq('product_id',productId).gte('service_date',new Date().toISOString().slice(0,10)).order('service_date').limit(45);
  if(error){$('availability-list').textContent=error.message;return}
  $('availability-list').innerHTML=(data||[]).map(x=>'<article class="item"><div><strong>'+esc(x.service_date)+'</strong><p>'+esc(x.available_units)+' units · '+(x.price_override==null?'Base rate':esc(x.price_override)+' override')+'</p></div><span class="tag">'+(x.is_closed?'Closed':'Open')+'</span></article>').join('')||'<div class="empty">No future dates configured yet.</div>';
 }
}
$('availability-product').addEventListener('change',loadAvailability);
$('availability-room-type').addEventListener('change',loadAvailability);
$('room-type-form').addEventListener('submit',async e=>{
 e.preventDefault();const productId=$('availability-product').value;
 const payload={product_id:productId,name:$('room-name').value.trim(),max_occupancy:Number($('room-occupancy').value),base_price:Number($('room-price').value),currency:$('room-currency').value.trim().toUpperCase(),total_rooms:Number($('room-total').value),is_active:true};
 const {error}=await db.from('hotel_room_types').insert(payload);
 if(error){msg('room-type-message',error.message);return}
 e.target.reset();msg('room-type-message','Room type saved.');await loadRoomTypes();
});
$('availability-form').addEventListener('submit',async e=>{
 e.preventDefault();const start=$('availability-start').value,end=$('availability-end').value;
 if(!start||!end||end<start){msg('availability-message','Choose a valid date range.');return}
 const productId=$('availability-product').value,roomId=$('availability-room-type').value;
 if(type==='hotel'&&!roomId){msg('availability-message','Create/select a room type first.');return}
 const rows=[];for(let d=new Date(start+'T00:00:00');d<=new Date(end+'T00:00:00');d.setDate(d.getDate()+1)){
  const day=localDate(d);
  if(type==='hotel')rows.push({room_type_id:roomId,stay_date:day,available_rooms:Number($('availability-units').value),price_override:$('availability-price').value===''?null:Number($('availability-price').value),is_closed:$('availability-closed').checked,min_stay:Number($('availability-min-stay').value||1)});
  else rows.push({product_id:productId,service_date:day,available_units:Number($('availability-units').value),price_override:$('availability-price').value===''?null:Number($('availability-price').value),is_closed:$('availability-closed').checked,note:null});
 }
 const table=type==='hotel'?'hotel_room_inventory':'provider_availability';
 const conflict=type==='hotel'?'room_type_id,stay_date':'product_id,service_date';
 msg('availability-message','Saving '+rows.length+' daily records…');
 const {error}=await db.from(table).upsert(rows,{onConflict:conflict});
 if(error){msg('availability-message',error.message);return}
 msg('availability-message','Saved availability and rates for '+rows.length+' dates.');await loadAvailability();
});
async function loadBookings(){
 const box=$('bookings-list');box.innerHTML='<p class="muted">Loading…</p>';
 const {data,error}=await db.rpc('partner_booking_requests');
 if(error){box.textContent=error.message;return}
 if(!data?.length){box.innerHTML='<div class="empty">No booking requests for your listings yet.</div>';return}
 box.innerHTML=data.map(b=>{
  const response=b.partner_response;
  const state=response==='accepted'?'Accepted by partner':response==='declined'?'Declined by partner':'Awaiting your response';
  const actions=!response?'<div class="response-actions"><button class="btn" data-response="accepted" data-item-id="'+esc(b.booking_item_id)+'">Accept request</button><button class="btn secondary" data-response="declined" data-item-id="'+esc(b.booking_item_id)+'">Decline</button></div>':'';
  return '<article class="item"><div><strong>'+esc(b.booking_reference)+' · '+esc(b.service_title)+'</strong><p>'+esc(b.customer_name)+' · '+esc(b.travel_start||'Dates not set')+(b.travel_end?' – '+esc(b.travel_end):'')+' · Qty '+esc(b.quantity)+'</p><span class="tag">'+esc(b.booking_status)+' · '+state+'</span>'+(b.partner_note?'<p class="muted">Your note: '+esc(b.partner_note)+'</p>':'')+actions+'</div><small class="muted">'+new Date(b.requested_at).toLocaleString()+'</small></article>';
 }).join('');
 box.querySelectorAll('[data-response]').forEach(button=>button.addEventListener('click',async()=>{
  const decision=button.dataset.response;
  const verb=decision==='accepted'?'accept':'decline';
  if(!confirm('Are you sure you want to '+verb+' this booking request? This response cannot be changed in the portal.'))return;
  const group=button.closest('.item');group.querySelectorAll('button').forEach(x=>x.disabled=true);
  const {error}=await db.rpc('partner_respond_booking',{p_booking_item_id:button.dataset.itemId,p_decision:decision,p_note:null});
  if(error){alert(error.message);group.querySelectorAll('button').forEach(x=>x.disabled=false);return}
  await loadBookings();
 }));
}
const opts=productTypeOptions();$('p-type').innerHTML=opts.map(o=>'<option value="'+o[0]+'">'+o[1]+'</option>').join('');db.auth.getSession().then(({data})=>{if(data.session){user=data.session.user;loadAccess()}});
})();