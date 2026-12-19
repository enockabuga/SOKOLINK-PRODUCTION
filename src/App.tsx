import { useEffect, useMemo, useState } from 'react';
import { supabase, configured } from './supabase';
import { counties } from './counties';
import { ShoppingBag, Store, Bike, LayoutDashboard, MapPin, LogOut, Plus, RefreshCw, Camera, UserCircle } from 'lucide-react';
import { useTranslation } from 'react-i18next';
import { calculateBasketEstimate } from './features/cart/pricing';

type Role='customer'|'vendor'|'rider'|'admin';
type Profile={id:string;full_name:string;phone:string|null;role:Role;county:string|null;town:string|null;avatar_url?:string|null};
type Product={id:string;name:string;description:string|null;category:string;price_kes:number;stock_quantity:number;county:string;town:string;vendor_id:string;is_active:boolean};
type Order={id:string;status:string;payment_status:string;county:string;town:string;delivery_address:string;total_kes:number;created_at:string;customer_id:string;rider_id:string|null};
type VendorApplication={id:string;user_id:string;business_name:string;business_category:string;business_phone:string;county:string;town:string;physical_address:string;description:string|null;status:string;created_at:string};
type RiderApplication={id:string;user_id:string;full_name:string;phone:string;transport_type:string;vehicle_registration:string|null;county:string;town:string;operating_areas:string;emergency_contact:string|null;payout_phone:string|null;status:string;review_note:string|null;created_at:string};
type VendorOrder={id:string;parent_order_id:string;vendor_id:string;status:string;subtotal_kes:number;delivery_fee_kes:number;created_at:string};
const money=(n:number)=>`KSh ${Number(n||0).toLocaleString('en-KE')}`;
const tabs: {role:Role;label:string;Icon:any}[]=[{role:'customer',label:'Shop',Icon:ShoppingBag},{role:'vendor',label:'Vendor',Icon:Store},{role:'rider',label:'Rider',Icon:Bike},{role:'admin',label:'Admin',Icon:LayoutDashboard}];

export default function App(){
 const {t:translate,i18n}=useTranslation();
 const [session,setSession]=useState<any>(null),[profile,setProfile]=useState<Profile|null>(null),[role,setRole]=useState<Role>('customer');
 const [workspaceOpen,setWorkspaceOpen]=useState<Role|null>('customer');
 const [email,setEmail]=useState(''),[password,setPassword]=useState(''),[fullName,setFullName]=useState(''),[phone,setPhone]=useState('');
 const [products,setProducts]=useState<Product[]>([]),[orders,setOrders]=useState<Order[]>([]),[county,setCounty]=useState('Nairobi'),[town,setTown]=useState(''),[query,setQuery]=useState(''),[category,setCategory]=useState('All'),[cart,setCart]=useState<Record<string,number>>({});
 const [notice,setNotice]=useState(''),[busy,setBusy]=useState(false),[address,setAddress]=useState(''),[paymentPhone,setPaymentPhone]=useState(''),[profileOpen,setProfileOpen]=useState(false),[avatarUrl,setAvatarUrl]=useState('');
 const [newProduct,setNewProduct]=useState({name:'',description:'',category:'Groceries',price:'',stock:'',town:''});
 const [riderTown,setRiderTown]=useState(''),[vendorTown,setVendorTown]=useState('');
 const [metrics,setMetrics]=useState<any[]>([]);
 const [vendorForm,setVendorForm]=useState({business_name:'',business_category:'Groceries',business_phone:'',county:'Nairobi',town:'',physical_address:'',description:''});
 const [vendorApplication,setVendorApplication]=useState<VendorApplication|null>(null);
 const [vendorApplications,setVendorApplications]=useState<VendorApplication[]>([]);
 const [riderApplication,setRiderApplication]=useState<RiderApplication|null>(null);
 const [riderApplications,setRiderApplications]=useState<RiderApplication[]>([]);
 const [vendorOrders,setVendorOrders]=useState<VendorOrder[]>([]);
 const [activeRoles,setActiveRoles]=useState<Role[]>(['customer']);
 const [deliveryOtp,setDeliveryOtp]=useState('');
 const [deliveryOtpInput,setDeliveryOtpInput]=useState('');
 const [riderAvailable,setRiderAvailable]=useState(false);
 const [riderForm,setRiderForm]=useState({full_name:'',phone:'',transport_type:'Motorcycle',vehicle_registration:'',county:'Nairobi',town:'',operating_areas:'',emergency_contact:'',payout_phone:''});
 const say=(s:string)=>{setNotice(s);window.setTimeout(()=>setNotice(''),4500)};
 useEffect(()=>{if(!supabase)return;supabase.auth.getSession().then(({data})=>setSession(data.session));const {data:{subscription}}=supabase.auth.onAuthStateChange((_e,s)=>setSession(s));return()=>subscription.unsubscribe()},[]);
 useEffect(()=>{if(session?.user){loadProfile()}else{setProfile(null)}},[session]);
 async function loadProfile(){if(!supabase||!session)return;const {data,error}=await supabase.from('profiles').select('*').eq('id',session.user.id).single();if(error){say('Profile setup is incomplete. Contact platform support.');return}setProfile(data);setAvatarUrl(data.avatar_url||'');setRole(data.role);setCounty(data.county||'Nairobi');setFullName(data.full_name||'');setPhone(data.phone||'');setTown(data.town||'');}
 async function loadVendorApplication(){if(!supabase||!profile)return;const {data,error}=await supabase.from('vendor_applications').select('*').eq('user_id',profile.id).maybeSingle();if(!error&&data){setVendorApplication(data);setVendorForm({business_name:data.business_name,business_category:data.business_category,business_phone:data.business_phone,county:data.county,town:data.town,physical_address:data.physical_address,description:data.description||''})}}
 async function loadRiderApplication(){if(!supabase||!profile)return;const {data,error}=await supabase.from('rider_applications').select('*').eq('user_id',profile.id).maybeSingle();if(!error&&data){setRiderApplication(data);setRiderForm({full_name:data.full_name,phone:data.phone,transport_type:data.transport_type,vehicle_registration:data.vehicle_registration||'',county:data.county,town:data.town,operating_areas:data.operating_areas,emergency_contact:data.emergency_contact||'',payout_phone:data.payout_phone||''})}}
 async function submitRiderApplication(){if(!supabase||!profile)return;const f=riderForm;if(!f.full_name.trim()||!f.phone.trim()||!f.town.trim()||!f.operating_areas.trim())return say('Complete name, phone, town and operating areas.');setBusy(true);const payload={full_name:f.full_name.trim(),phone:f.phone.trim(),transport_type:f.transport_type,vehicle_registration:f.vehicle_registration.trim()||null,county:f.county,town:f.town.trim(),operating_areas:f.operating_areas.trim(),emergency_contact:f.emergency_contact.trim()||null,payout_phone:f.payout_phone.trim()||null};const {data:id,error}=await supabase.rpc('submit_rider_application',{p_application:payload});if(error){setBusy(false);return say(`Rider application could not be submitted: ${error.message}`)}const {data,error:loadError}=await supabase.from('rider_applications').select('*').eq('id',id).single();setBusy(false);if(loadError)return say(`Application submitted but could not be reloaded: ${loadError.message}`);setRiderApplication(data);say('Rider application submitted for review.')}
 async function reviewRiderApplication(id:string,decision:'approve'|'reject'|'request_information',note:string=''){if(!supabase)return;setBusy(true);const {error}=await supabase.rpc('review_rider_application',{p_application_id:id,p_decision:decision,p_review_note:note});setBusy(false);if(error)return say(`Rider review failed: ${error.message}`);say(decision==='approve'?'Rider approved.':decision==='reject'?'Rider application rejected.':'More rider information requested.');await loadData()}
 async function submitVendorApplication(){if(!supabase||!profile)return;const f=vendorForm;if(!f.business_name.trim()||!f.business_phone.trim()||!f.town.trim()||!f.physical_address.trim())return say('Complete business name, phone, town and physical address.');setBusy(true);const payload={business_name:f.business_name.trim(),business_category:f.business_category,business_phone:f.business_phone.trim(),county:f.county,town:f.town.trim(),physical_address:f.physical_address.trim(),description:f.description.trim()||null};const {data:id,error}=await supabase.rpc('submit_vendor_application',{p_application:payload});if(error){setBusy(false);return say(`Application could not be submitted: ${error.message}`)}const {data,error:loadError}=await supabase.from('vendor_applications').select('*').eq('id',id).single();setBusy(false);if(loadError)return say(`Application submitted but could not be reloaded: ${loadError.message}`);setVendorApplication(data);say('Vendor application submitted for review.');}
 async function reviewVendorApplication(id:string,decision:'approve'|'reject'){if(!supabase)return;setBusy(true);const {error}=await supabase.rpc('review_vendor_application',{p_application_id:id,p_decision:decision});setBusy(false);if(error)return say(`Review failed: ${error.message}`);say(decision==='approve'?'Vendor approved.':'Vendor application rejected.');await loadData();}
 async function loadData(){if(!supabase)return;setBusy(true); const p=await supabase.from('products').select('*').order('created_at',{ascending:false}).limit(150);if(!p.error)setProducts((p.data||[]).filter((item:Product)=>item.is_active||item.vendor_id===profile?.id));
 if(profile){
  const roles=await supabase.from('user_roles').select('role').eq('user_id',profile.id).eq('is_active',true);
  if(!roles.error){
   const grants=(roles.data||[]).map((item:{role:Role})=>item.role);
   setActiveRoles(Array.from(new Set<Role>(['customer',...grants])));
  }
  if(profile.role==='rider'||activeRoles.includes('rider')){
   const rider=await supabase.from('rider_profiles').select('availability').eq('user_id',profile.id).maybeSingle();
   if(!rider.error&&rider.data)setRiderAvailable(Boolean(rider.data.availability));
  }
  if(activeRoles.includes('vendor')||profile.role==='vendor'){
   const vo=await supabase.from('vendor_orders').select('*').eq('vendor_id',profile.id).order('created_at',{ascending:false}).limit(100);
   if(!vo.error)setVendorOrders(vo.data||[]);
  }
 }
 let q=supabase.from('orders').select('id,status,payment_status,county,town,delivery_address,total_kes,created_at,customer_id,rider_id').order('created_at',{ascending:false}).limit(100);
 if(profile?.role==='customer')q=q.eq('customer_id',profile.id);
 if(profile?.role==='rider')q=q.or(`rider_id.eq.${profile.id},and(status.eq.ready_for_pickup,rider_id.is.null)`);
 const o=await q;if(!o.error)setOrders(o.data||[]);
 if(profile?.role==='admin'){const m=await supabase.from('admin_county_summary').select('*');if(!m.error)setMetrics(m.data||[]);const va=await supabase
.from('vendor_applications')
.select('*')
.order('created_at',{ascending:false});

if(!va.error)setVendorApplications(va.data||[])}
 if(profile?.role==='admin'){
  const ra=await supabase.from('rider_applications').select('*').order('created_at',{ascending:false});
  if(!ra.error)setRiderApplications(ra.data||[]);
 }
 setBusy(false)}
 useEffect(()=>{if(profile){loadData();loadVendorApplication();loadRiderApplication()}},[profile]);
 useEffect(()=>{if(!supabase||!profile)return;const client=supabase;const channel=client.channel('market-updates').on('postgres_changes',{event:'*',schema:'public',table:'orders'},()=>loadData()).on('postgres_changes',{event:'*',schema:'public',table:'products'},()=>loadData()).subscribe();return()=>{client.removeChannel(channel)}},[profile]);
 const visible=useMemo(()=>products.filter(p=>p.county===county&&(!town||p.town.toLowerCase().includes(town.toLowerCase()))&&(category==='All'||p.category===category)&&p.name.toLowerCase().includes(query.toLowerCase())),[products,county,town,category,query]);
 const cartItems=Object.entries(cart).map(([id,qty])=>({product:products.find(p=>p.id===id),qty})).filter(x=>x.product&&x.qty>0) as {product:Product;qty:number}[];
 const basketEstimate=calculateBasketEstimate(
  cartItems.map(x=>({
   vendorId:x.product.vendor_id,
   unitPriceKes:x.product.price_kes,
   quantity:x.qty
  }))
 );
 const subtotal=basketEstimate.subtotalKes;
 const vendorIds=Array.from(new Set(cartItems.map(x=>x.product.vendor_id)));
 const estimatedDeliveryFee=basketEstimate.deliveryFeeKes;
 const estimatedTotal=basketEstimate.totalKes;
 async function signIn(){if(!supabase)return say('Add Supabase settings to .env before using accounts.');setBusy(true);const {error}=await supabase.auth.signInWithPassword({email,password});setBusy(false);if(error)say(error.message)}
 async function signUp(){if(!supabase)return say('Add Supabase settings to .env before using accounts.');if(!fullName.trim()||!phone.trim()||!email.trim())return say('Enter your name, phone number and email.');if(password.length<8)return say('Choose a password with at least 8 characters.');setBusy(true);const {error}=await supabase.auth.signUp({email:email.trim(),password,options:{data:{full_name:fullName.trim(),phone:phone.trim(),role:'customer',county,town}}});setBusy(false);if(error)say(error.message);else say('Customer account created. Verify your email if confirmation is enabled.')}
 async function resetPassword(){if(!supabase)return say('Add Supabase settings to .env before using accounts.');if(!email.trim())return say('Enter your account email first.');setBusy(true);const {error}=await supabase.auth.resetPasswordForEmail(email.trim(),{redirectTo:window.location.origin});setBusy(false);if(error)say(`Password reset could not be sent: ${error.message}`);else say('If an account exists for that email, a password reset link is on its way.')}
 async function saveProfile(){if(!supabase||!session?.user||!profile)return;if(!fullName.trim()||!phone.trim()||!town.trim())return say('Please enter your full name, phone number and town.');setBusy(true);const {data,error}=await supabase.from('profiles').update({full_name:fullName.trim(),phone:phone.trim(),county,town:town.trim()}).eq('id',session.user.id).select('*').single();setBusy(false);if(error)return say(`Could not save profile: ${error.message}`);setProfile(data);setAvatarUrl(data.avatar_url||avatarUrl);say('Profile saved successfully!');}
 async function uploadAvatar(file?:File){if(!file||!supabase||!session?.user)return;if(!file.type.startsWith('image/'))return say('Please choose an image file.');if(file.size>5*1024*1024)return say('Please choose an image smaller than 5 MB.');setBusy(true);const ext=(file.name.split('.').pop()||'jpg').toLowerCase().replace(/[^a-z0-9]/g,'')||'jpg';const path=`${session.user.id}/avatar.${ext}`;const {error:uploadError}=await supabase.storage.from('profile-photos').upload(path,file,{upsert:true,contentType:file.type});if(uploadError){setBusy(false);return say(`Photo upload failed: ${uploadError.message}`)}const {data:publicData}=supabase.storage.from('profile-photos').getPublicUrl(path);const url=`${publicData.publicUrl}?v=${Date.now()}`;const {data,error}=await supabase.from('profiles').update({avatar_url:url}).eq('id',session.user.id).select('*').single();setBusy(false);if(error)return say(`Photo uploaded but profile update failed: ${error.message}`);setProfile(data);setAvatarUrl(url);say('Profile picture updated successfully!');}
 async function logout(){await supabase?.auth.signOut();setCart({});setProfileOpen(false);}
 async function createOrder(){if(!supabase||!profile)return;if(!cartItems.length)return say('Add products to your basket.');if(!address.trim()||!town.trim())return say('Enter your town and full delivery address.');setBusy(true);
 const paymentPhoneValue=(paymentPhone||phone).trim();
 const payload={customer_id:profile.id,county,town,delivery_address:address.trim(),phone:paymentPhoneValue,payment_method:'mpesa',items:cartItems.map(x=>({product_id:x.product.id,quantity:x.qty,unit_price:x.product.price_kes,vendor_id:x.product.vendor_id}))};
 const {data,error}=await supabase.rpc('create_marketplace_order',{p_order:payload});
 setBusy(false);if(error)return say(error.message);setCart({});await loadData();say(`Order created: ${data}. Proceed to M-Pesa payment from order details.`)}
 async function cancelOrder(orderId:string){
  if(!supabase)return;
  if(!window.confirm('Cancel this unpaid order and restore its reserved stock?'))return;
  setBusy(true);
  const {error}=await supabase.rpc('cancel_unpaid_marketplace_order',{
   p_order_id:orderId,
   p_reason:'Cancelled by customer'
  });
  setBusy(false);
  if(error)return say(error.message);
  say('Order cancelled and reserved stock restored.');
  await loadData();
 }
async function addProduct() {
  if (!supabase || !profile) return;

  const name = newProduct.name.trim();
  const price = Number(newProduct.price);
  const stock = Number(newProduct.stock);

  if (!name) {
    say('Please enter the product name.');
    return;
  }

  if (!newProduct.price || !Number.isFinite(price) || price <= 0) {
    say('Enter a valid product price greater than zero.');
    return;
  }

  if (
    newProduct.stock === '' ||
    !Number.isInteger(stock) ||
    stock < 0
  ) {
    say('Enter a valid stock quantity (zero or more).');
    return;
  }

  const p = {
    name,
    description: newProduct.description.trim(),
    category: newProduct.category,
    price_kes: price,
    stock_quantity: stock,
    county: profile.county || county,
    town: newProduct.town.trim() || profile.town || ''
  };

  if (!p.town.trim()) {
    say('Enter the town or area where this product is available.');
    return;
  }

  setBusy(true);
  const rpc = await supabase.rpc('publish_vendor_product', { p_product: p });

  if (!rpc.error) {
    setBusy(false);
    say(rpc.data ? 'Product listed successfully.' : 'Product could not be listed.');

    setNewProduct({
      name: '',
      description: '',
      category: 'Groceries',
      price: '',
      stock: '',
      town: ''
    });

    await loadData();
    return;
  }

  const rpcMissing = rpc.error.code === 'PGRST202' ||
    rpc.error.message.toLowerCase().includes('could not find the function');

  if (rpcMissing) {
    const vendorProfile = await supabase
      .from('vendor_profiles')
      .select('*')
      .eq('user_id', profile.id)
      .maybeSingle();

    if (!vendorProfile.data) {
      const createVendorProfile = await supabase
        .from('vendor_profiles')
        .insert({
          user_id: profile.id,
          business_name: profile.full_name,
          category: p.category,
          approval_status: 'approved'
        })
        .select('*')
        .single();

      if (createVendorProfile.error) {
        setBusy(false);
        say(`Could not prepare vendor listing: ${createVendorProfile.error.message}`);
        return;
      }
    } else if (vendorProfile.data.approval_status !== 'approved') {
      setBusy(false);
      say('Your vendor account is not approved for publishing.');
      return;
    }

    const directInsert = await supabase
      .from('products')
      .insert({ ...p, vendor_id: profile.id })
      .select('*')
      .single();

    setBusy(false);
    if (directInsert.error) {
      say(`Could not publish product: ${directInsert.error.message}`);
      return;
    }

    say('Product listed successfully.');
    setNewProduct({
      name: '',
      description: '',
      category: 'Groceries',
      price: '',
      stock: '',
      town: ''
    });
    await loadData();
    return;
  }

  setBusy(false);
  say(`Could not publish product: ${rpc.error.message}`);
}
 async function changeStatus(id:string,status:string){if(!supabase)return;const {error}=await supabase.rpc('update_order_status',{p_order_id:id,p_status:status});if(error)say(error.message);else{say('Order updated.');loadData()}}
  async function updateListing(product:Product,stock:number,isActive:boolean){
   if(!supabase)return;
   setBusy(true);
   const rpc=await supabase.rpc('update_vendor_product',{
    p_product_id:product.id,
    p_stock:stock,
    p_is_active:isActive
   });
   if(!rpc.error){
    setBusy(false);
    say(isActive?'Listing updated.':'Listing deactivated.');
    await loadData();
    return;
   }
   const rpcMissing=rpc.error.code==='PGRST202'||rpc.error.message.toLowerCase().includes('could not find the function');
   if(rpcMissing){
    const direct=await supabase
     .from('products')
     .update({stock_quantity:stock,is_active:isActive})
     .eq('id',product.id)
     .eq('vendor_id',profile?.id);
    setBusy(false);
    if(direct.error)return say(`Could not update listing: ${direct.error.message}`);
    say(isActive?'Listing updated.':'Listing deactivated.');
    await loadData();
    return;
   }
   setBusy(false);
   say(`Could not update listing: ${rpc.error.message}`);
  }
 async function acceptJob(id:string){if(!supabase)return;const {error}=await supabase.rpc('claim_delivery',{p_order_id:id});if(error)say(error.message);else{say('Delivery assigned to you.');loadData()}}
  async function changeVendorOrderStatus(id:string,status:string){if(!supabase)return;setBusy(true);const {error}=await supabase.rpc('update_vendor_order_status',{p_vendor_order_id:id,p_status:status,p_reason:'Updated by vendor'});setBusy(false);if(error)return say(error.message);say(`Vendor order updated to ${status.replaceAll('_',' ')}.`);await loadData()}
 async function requestPayout(recipientType:'vendor'|'rider'){if(!supabase)return;const raw=window.prompt(`Enter payout amount in KSh for ${recipientType}:`);if(!raw)return;const amount=Number(raw);if(!Number.isSafeInteger(amount)||amount<=0)return say('Enter a valid whole-KSh payout amount.');setBusy(true);const {error}=await supabase.rpc('request_payout',{p_recipient_type:recipientType,p_amount_kes:amount});setBusy(false);if(error)return say(`Payout request failed: ${error.message}`);say('Payout submitted for administrative review.')}
 async function pay(orderId:string){if(!supabase)return;const {data,error}=await supabase.functions.invoke('mpesa-stk',{body:{order_id:orderId,phone:paymentPhone||profile?.phone}});if(error)say(error.message);else say(data?.message||'Payment request submitted. Check your phone.')}
 async function generateDeliveryOtp(orderId:string){
  if(!supabase)return;
  setBusy(true);
  const {data,error}=await supabase.rpc('create_delivery_otp',{p_order_id:orderId});
  setBusy(false);
  if(error)return say(error.message);
  setDeliveryOtp(String(data||''));
  say('Delivery OTP generated. Share it with the assigned rider only after collection.');
 }
 async function recordRiderLocation(orderId:string){
  if(!navigator.geolocation){return say('GPS location is not available in this browser.');}
  setBusy(true);
  navigator.geolocation.getCurrentPosition(
   async position=>{
    if(!supabase){setBusy(false);return;}
    const {error}=await supabase.rpc('record_rider_location',{
     p_order_id:orderId,
     p_latitude:position.coords.latitude,
     p_longitude:position.coords.longitude,
     p_accuracy:position.coords.accuracy
    });
    setBusy(false);
    if(error)say(error.message);else say('Rider location updated.');
   },
   error=>{
    setBusy(false);
    say(`Location unavailable: ${error.message}`);
   },
   {enableHighAccuracy:true,timeout:10000,maximumAge:30000}
  );
 }
 async function verifyDeliveryOtp(orderId:string){
  if(!supabase)return;
  const otp=deliveryOtpInput.trim();
  if(!/^[0-9]{6}$/.test(otp))return say('Enter the 6-digit customer delivery OTP.');
  setBusy(true);
  let latitude:number|null=null;
  let longitude:number|null=null;
  if(navigator.geolocation){
   await new Promise<void>(resolve=>{
    navigator.geolocation.getCurrentPosition(
     position=>{latitude=position.coords.latitude;longitude=position.coords.longitude;resolve()},
     ()=>resolve(),
     {enableHighAccuracy:true,timeout:8000,maximumAge:30000}
    );
   });
  }
  const {error}=await supabase.rpc('verify_delivery_otp',{
   p_order_id:orderId,
   p_otp:otp,
   p_latitude:latitude,
   p_longitude:longitude,
   p_photo_path:null
  });
  setBusy(false);
  if(error)return say(error.message);
  setDeliveryOtpInput('');
  say('Delivery proof verified.');
  await loadData();
 }
 async function toggleRiderAvailability(){
  if(!supabase)return;
  setBusy(true);
  const next=!riderAvailable;
  const {error}=await supabase.rpc('set_rider_availability',{p_available:next});
  setBusy(false);
  if(error)return say(error.message);
  setRiderAvailable(next);
  say(next?'You are now available for deliveries.':'You are now offline.');
  await loadData();
 }
 if(!configured)return <div className="shell"><Header/><div className="notice"><b>Setup required before live use</b><p>This production starter needs a Supabase project. Follow SETUP.md in the downloaded project, add your project URL and public anon key to <code>.env</code>, then run the app.</p></div><p className="muted">The national county directory is built in. Live customer/vendor/rider/admin accounts and shared data activate after backend setup.</p><CountyPreview/></div>;
 if(!session)return <div className="shell"><Header/><div className="card"><h2>{translate('signInTitle')}</h2><label>{translate('email')}</label><input value={email} onChange={e=>setEmail(e.target.value)} type="email" placeholder="you@example.com"/><label>{translate('password')}</label><input value={password} onChange={e=>setPassword(e.target.value)} type="password"/><button className="primary" disabled={busy} onClick={signIn}>{translate('signIn')}</button><button className="ghost" disabled={busy} onClick={resetPassword}>{translate('forgotPassword')}</button><hr/><h3>{translate('createCustomer')}</h3><label>{translate('fullName')}</label><input value={fullName} onChange={e=>setFullName(e.target.value)} autoComplete="name"/><label>{translate('phone')}</label><input value={phone} onChange={e=>setPhone(e.target.value)} placeholder="07XXXXXXXX" autoComplete="tel"/><label>{translate('county')}</label><select value={county} onChange={e=>setCounty(e.target.value)}>{counties.map(c=><option key={c}>{c}</option>)}</select><label>{translate('town')}</label><input value={town} onChange={e=>setTown(e.target.value)}/><label>{translate('email')}</label><input value={email} onChange={e=>setEmail(e.target.value)} type="email" autoComplete="email"/><label>{translate('passwordHint')}</label><input value={password} onChange={e=>setPassword(e.target.value)} type="password" autoComplete="new-password"/><button className="primary" disabled={busy} onClick={signUp}>{translate('createAccount')}</button><p className="muted">{translate('customerSignupNote')} Administrative access cannot be requested here.</p></div><CountyPreview/>{notice&&<div className="toast">{notice}</div>}</div>;
 return <div className="shell"><Header/><div className="topline"><div style={{display:'flex',alignItems:'center',gap:10}}><div style={{width:42,height:42,borderRadius:'50%',overflow:'hidden',background:'#eef2f7',display:'grid',placeItems:'center'}}>{avatarUrl?<img src={avatarUrl} alt="" style={{width:'100%',height:'100%',objectFit:'cover'}}/>:<UserCircle size={32} color="#8290a3"/>}</div><div><b>{profile?.full_name||'SokoLink user'}</b><div className="muted">{profile?.role?.toUpperCase()} · {profile?.county||'County not set'}</div></div></div><div className="rowactions"><button className="ghost" onClick={()=>setProfileOpen(v=>!v)}>{profileOpen?'Close profile':'My profile'}</button><button className="ghost" onClick={logout}><LogOut size={16}/> Sign out</button></div></div>
 {profileOpen&&<section className="card"><h2>My profile</h2><p className="muted">Keep your contact and delivery area details up to date.</p><div style={{display:'flex',alignItems:'center',gap:16,margin:'16px 0'}}><div style={{width:88,height:88,borderRadius:'50%',overflow:'hidden',background:'#eef2f7',display:'grid',placeItems:'center',border:'2px solid #d7dee8'}}>{avatarUrl?<img src={avatarUrl} alt="Profile" style={{width:'100%',height:'100%',objectFit:'cover'}}/>:<UserCircle size={64} color="#8290a3"/>}</div><div><label htmlFor="profile-photo" style={{display:'inline-flex',alignItems:'center',gap:8,cursor:'pointer'}}><span className="primary" style={{display:'inline-flex',alignItems:'center',gap:8,padding:'10px 14px',borderRadius:8}}><Camera size={16}/> Upload profile photo</span></label><input id="profile-photo" type="file" accept="image/*" style={{display:'none'}} onChange={e=>{const file=e.target.files?.[0];if(file)uploadAvatar(file);e.currentTarget.value='';}}/><div className="muted" style={{fontSize:12,marginTop:6}}>JPG, PNG or other image · maximum 5 MB</div></div></div><label>Full name</label><input value={fullName} onChange={e=>setFullName(e.target.value)} placeholder="Your full name"/><label>Phone number</label><input value={phone} onChange={e=>setPhone(e.target.value)} placeholder="07XXXXXXXX"/><label>County</label><select value={county} onChange={e=>setCounty(e.target.value)}>{counties.map(c=><option key={c}>{c}</option>)}</select><label>Town / area</label><input value={town} onChange={e=>setTown(e.target.value)} placeholder="Your town or area"/><button className="primary" disabled={busy} onClick={saveProfile}>Save profile</button></section>}
 <div className="workspace-list">

{tabs
.filter(t =>
t.role === 'customer' ||
profile?.role === 'admin' ||
t.role === profile?.role ||
(t.role === 'vendor' && activeRoles.includes('vendor')) ||
(t.role === 'rider' && activeRoles.includes('rider'))
)
.map(t => (

<section className="workspace-card" key={t.role}>

<button
className="workspace-heading"
onClick={() => {
setWorkspaceOpen(
workspaceOpen === t.role ? null : t.role
);
if(t.role==='customer'||t.role===profile?.role||activeRoles.includes(t.role)){setRole(t.role)}
}}
>

<span style={{display:'flex',alignItems:'center',gap:12}}>
<t.Icon size={22}/>
<strong>{t.role === 'customer' ? translate('customerWorkspace') :
t.role === 'vendor' ? translate('vendorWorkspace') :
t.role === 'rider' ? translate('riderWorkspace') :
translate('adminWorkspace')}</strong>
</span>

<span>{workspaceOpen === t.role ? '−' : '+'}</span>

</button>

{workspaceOpen === t.role && (
<div className="workspace-content">
{t.role === 'customer' && role === 'customer' && workspaceOpen === 'customer' && (
<>
<h2>{translate('shopLocal')}</h2>

<div className="card">
<label>County</label>
<select value={county} onChange={e=>setCounty(e.target.value)}>
{counties.map(c=><option key={c}>{c}</option>)}
</select>

<label>Town / area</label>
<input value={town} onChange={e=>setTown(e.target.value)} placeholder="Your town"/>

<input value={query} onChange={e=>setQuery(e.target.value)} placeholder="Search products"/>

<select value={category} onChange={e=>setCategory(e.target.value)}>
{['All','Groceries','Food','Pharmacy','Home essentials'].map(x=><option key={x}>{x}</option>)}
</select>
</div>

<div className="products">
{visible.map(p=><div className="product" key={p.id}>
<b>{p.name}</b>
<p className="muted">{p.category} · {p.town}</p>
<strong>{money(p.price_kes)}</strong>
<p className="muted">{p.stock_quantity} in stock</p>
<button className="primary" onClick={()=>setCart(c=>({...c,[p.id]:Math.min((c[p.id]||0)+1,p.stock_quantity)}))}>Add to basket</button>
</div>)}
</div>

<div className="card">
<h3>{translate('basket')} · {cartItems.length}</h3>
{cartItems.map(x=><div className="rowcard" key={x.product.id}>
 <div><b>{x.product.name}</b><span>{money(x.product.price_kes*x.qty)}</span></div>
 <div className="rowactions">
  <button className="ghost" onClick={()=>setCart(c=>({...c,[x.product.id]:Math.max(0,(c[x.product.id]||0)-1)}))}>−</button>
  <strong>{x.qty}</strong>
  <button className="ghost" onClick={()=>setCart(c=>({...c,[x.product.id]:Math.min((c[x.product.id]||0)+1,x.product.stock_quantity)}))}>+</button>
  <button className="ghost" onClick={()=>setCart(c=>{const next={...c};delete next[x.product.id];return next})}>Remove</button>
 </div>
</div>)}
<p>Products: {money(subtotal)}</p>
<p>Vendor deliveries: {vendorIds.length} × {money(150)} = {money(estimatedDeliveryFee)}</p>
<p>Service fee: {money(basketEstimate.serviceFeeKes)}</p>
<b>Estimated total: {money(estimatedTotal)}</b>
{vendorIds.map(vendorId=>{
 const vendorItems=cartItems.filter(x=>x.product.vendor_id===vendorId);
 const vendorSubtotal=vendorItems.reduce((sum,x)=>sum+x.product.price_kes*x.qty,0);
 return <p className="muted" key={vendorId}>Vendor {vendorId.slice(0,8)} · Products {money(vendorSubtotal)} · Delivery {money(150)}</p>;
})}
<p className="muted">The backend confirms inventory and the final total when the order is created. Delivery is currently a fixed KES 150 estimate per vendor, not a route-based quote.</p>
<label>Delivery address</label>
<input value={address} onChange={e=>setAddress(e.target.value)} placeholder="Estate, street, building, house number"/>
<button className="primary" disabled={busy} onClick={createOrder}>Place order</button>
</div>

<h3>My orders</h3>
<Orders orders={orders} onPay={pay} onCancel={cancelOrder} onOtp={generateDeliveryOtp} paymentPhone={paymentPhone} setPaymentPhone={setPaymentPhone}/>
{deliveryOtp&&<div className="notice"><b>Delivery OTP: {deliveryOtp}</b><p className="muted">Share this six-digit code with the assigned rider only at delivery.</p></div>}
</>
)}
{t.role === 'vendor' && role === 'vendor' && workspaceOpen === 'vendor' && (
<>
<h2>Vendor Dashboard</h2>

<div className="card">
<h3>List a product</h3>

{(['name','description','town','price','stock'] as const).map(k=>(
<label key={k}>
{k}
<input
value={newProduct[k]}
type={k==='price'||k==='stock'?'number':'text'}
onChange={e=>setNewProduct(p=>({...p,[k]:e.target.value}))}
/>
</label>
))}

<label>Category</label>
<select
value={newProduct.category}
onChange={e=>setNewProduct(p=>({...p,category:e.target.value}))}
>
{['Groceries','Food','Pharmacy','Home essentials'].map(x=>(
<option key={x}>{x}</option>
))}
</select>

<button className="primary" onClick={addProduct}>
Publish product
</button>
</div>

<button className="primary" disabled={busy} onClick={()=>requestPayout('vendor')}>Request vendor payout</button>

<h3>Vendor fulfillment orders</h3>
{vendorOrders.length?vendorOrders.map(order=>{
 const nextStatus=order.status==='awaiting_vendor_acceptance'
  ?'accepted'
  :order.status==='accepted'
  ?'preparing'
  :order.status==='preparing'
  ?'ready_for_collection'
  :'';
 return <div className="rowcard" key={order.id}>
  <div>
   <b>Fulfillment {order.id.slice(0,8)}</b>
   <span>Parent order {order.parent_order_id.slice(0,8)}</span>
   <strong>{money(order.subtotal_kes)} · Delivery {money(order.delivery_fee_kes)}</strong>
   <em>{order.status.replaceAll('_',' ')}</em>
  </div>
  {nextStatus&&<button className="primary" disabled={busy} onClick={()=>changeVendorOrderStatus(order.id,nextStatus)}>
   {nextStatus==='accepted'?'Accept':nextStatus==='preparing'?'Start preparing':'Mark ready'}
  </button>}
 </div>;
 }):<p className="muted">No vendor fulfillment orders.</p>}

<h3>My listings</h3>

{products.filter(p=>p.vendor_id===profile?.id).map(p=>(
<div className="rowcard" key={p.id}>
<div>
<b>{p.name}</b>
<span>{p.category} · {p.town}</span>
<strong>{money(p.price_kes)} · Stock {p.stock_quantity}</strong>
</div>
<div className="rowactions">
<button className="ghost" disabled={busy} onClick={()=>updateListing(p,Math.max(0,p.stock_quantity-1),p.is_active)}>− Stock</button>
<button className="ghost" disabled={busy} onClick={()=>updateListing(p,p.stock_quantity+1,p.is_active)}>+ Stock</button>
<button className={p.is_active?'ghost':'primary'} disabled={busy} onClick={()=>updateListing(p,p.stock_quantity,!p.is_active)}>{p.is_active?'Deactivate':'Activate'}</button>
</div>
</div>
))}

<h3>Orders containing your products</h3>

<Orders orders={orders} onStatus={changeStatus}/>

</>
)}
{t.role === 'rider' && role === 'rider' && workspaceOpen === 'rider' && (
<>
<h2>Rider Dashboard</h2>

<div className="card">
<h3>Delivery management</h3>
<div className="rowactions">
<strong>Availability:</strong>
<button className={riderAvailable?'primary':'ghost'} disabled={busy} onClick={toggleRiderAvailability}>
{riderAvailable?'Online · Go offline':'Offline · Go online'}
</button>
</div>

<p>Delivery jobs are shown for your registered county.</p>

<p className="muted">
Your profile must be verified before accepting live deliveries.
</p>

<button className="ghost" onClick={loadData}>
<RefreshCw size={15}/> Refresh jobs
</button>
</div>

<div className="card">
<h3>Rider application</h3>
{riderApplication&&<p><b>Application status:</b> {riderApplication.status.replaceAll('_',' ').toUpperCase()}</p>}
{riderApplication?.review_note&&<p className="notice">{riderApplication.review_note}</p>}
<label>Full name</label>
<input value={riderForm.full_name} onChange={e=>setRiderForm(f=>({...f,full_name:e.target.value}))}/>
<label>Phone number</label>
<input value={riderForm.phone} onChange={e=>setRiderForm(f=>({...f,phone:e.target.value}))} placeholder="07XXXXXXXX"/>
<label>Transport type</label>
<select value={riderForm.transport_type} onChange={e=>setRiderForm(f=>({...f,transport_type:e.target.value}))}>
{['Motorcycle','Bicycle','Tuk-tuk','Car','Pickup','Van','Truck','Walking courier','Courier partner'].map(x=><option key={x}>{x}</option>)}
</select>
<label>Vehicle registration (where applicable)</label>
<input value={riderForm.vehicle_registration} onChange={e=>setRiderForm(f=>({...f,vehicle_registration:e.target.value}))}/>
<label>County</label>
<select value={riderForm.county} onChange={e=>setRiderForm(f=>({...f,county:e.target.value}))}>{counties.map(c=><option key={c}>{c}</option>)}</select>
<label>Town</label>
<input value={riderForm.town} onChange={e=>setRiderForm(f=>({...f,town:e.target.value}))}/>
<label>Operating areas</label>
<textarea value={riderForm.operating_areas} onChange={e=>setRiderForm(f=>({...f,operating_areas:e.target.value}))} placeholder="Estates, towns or routes"/>
<label>Emergency contact</label>
<input value={riderForm.emergency_contact} onChange={e=>setRiderForm(f=>({...f,emergency_contact:e.target.value}))}/>
<label>M-Pesa payout phone</label>
<input value={riderForm.payout_phone} onChange={e=>setRiderForm(f=>({...f,payout_phone:e.target.value}))} placeholder="07XXXXXXXX"/>
<button className="primary" disabled={busy} onClick={submitRiderApplication}>
{riderApplication?'Update rider application':'Submit rider application'}
</button>
</div>

<button className="primary" disabled={busy} onClick={()=>requestPayout('rider')}>Request rider payout</button>

<h3>Available Deliveries</h3>

<Orders
orders={orders.filter(o=>o.status==='ready_for_pickup'&&!o.rider_id)}
onAccept={acceptJob}
/>

<h3>My Deliveries</h3>

<Orders
orders={orders.filter(o=>o.rider_id===profile?.id)}
onStatus={changeStatus}
 onLocation={recordRiderLocation}
 onVerifyOtp={verifyDeliveryOtp}
 deliveryOtpInput={deliveryOtpInput}
 setDeliveryOtpInput={setDeliveryOtpInput}
/>
</>
)}
{t.role === 'admin' && role === 'admin' && profile?.role === 'admin' && workspaceOpen === 'admin' && (
<>
<h2>National Administration Dashboard</h2>

<div className="stats">
<div>
<b>{orders.length}</b>
<span>Orders visible</span>
</div>

<div>
<b>{metrics.length}</b>
<span>County summaries</span>
</div>

<div>
<b>{products.length}</b>
<span>Active products</span>
</div>
</div>

<h2>Vendor Application Management</h2>

<section className="card">
<h3>Pending applications ({vendorApplications.filter(a=>a.status==='pending').length})</h3>

{vendorApplications.filter(a=>a.status==='pending').map(a=>(
<div className="rowcard" key={a.id}>
<div>
<b>{a.business_name}</b>
<span>{a.business_category} · {a.county} · {a.town}</span>
<span>{a.business_phone} · {a.physical_address}</span>
<span>{a.description}</span>
</div>

<div className="rowactions">
<button className="primary" disabled={busy} onClick={()=>reviewVendorApplication(a.id,'approve')}>Approve</button>
<button className="ghost" disabled={busy} onClick={()=>reviewVendorApplication(a.id,'reject')}>Reject</button>
</div>
</div>
))}

{!vendorApplications.some(a=>a.status==='pending') && <p>No pending applications.</p>}
</section>

<section className="card">
<h3>Approved vendors ({vendorApplications.filter(a=>a.status==='approved').length})</h3>

{vendorApplications.filter(a=>a.status==='approved').map(a=>(
<div className="rowcard" key={a.id}>
<div>
<b>{a.business_name}</b>
<span>{a.business_category} · {a.county} · {a.town}</span>
<span>{a.business_phone}</span>
<strong>APPROVED</strong>
</div>
</div>
))}

{!vendorApplications.some(a=>a.status==='approved') && <p>No approved vendors yet.</p>}
</section>

<section className="card">
<h3>Rejected applications ({vendorApplications.filter(a=>a.status==='rejected').length})</h3>

{vendorApplications.filter(a=>a.status==='rejected').map(a=>(
<div className="rowcard" key={a.id}>
<div>
<b>{a.business_name}</b>
<span>{a.business_category} · {a.county} · {a.town}</span>
<span>{a.business_phone}</span>
<strong>REJECTED</strong>
</div>
</div>
))}

{!vendorApplications.some(a=>a.status==='rejected') && <p>No rejected applications.</p>}
</section>

<h2>Rider Application Management</h2>
<section className="card">
<h3>Pending rider applications ({riderApplications.filter(a=>a.status==='pending'||a.status==='under_review'||a.status==='additional_information_required').length})</h3>
{riderApplications.filter(a=>a.status==='pending'||a.status==='under_review'||a.status==='additional_information_required').map(a=>(
<div className="rowcard" key={a.id}>
<div>
<b>{a.full_name}</b>
<span>{a.transport_type} · {a.county} · {a.town}</span>
<span>{a.phone} · {a.operating_areas}</span>
<span>Vehicle: {a.vehicle_registration||'Not applicable'}</span>
<strong>{a.status.replaceAll('_',' ').toUpperCase()}</strong>
</div>
<div className="rowactions">
<button className="primary" disabled={busy} onClick={()=>reviewRiderApplication(a.id,'approve')}>Approve</button>
<button className="ghost" disabled={busy} onClick={()=>reviewRiderApplication(a.id,'request_information','Additional identity or vehicle information is required.')}>Request information</button>
<button className="ghost" disabled={busy} onClick={()=>reviewRiderApplication(a.id,'reject','Application did not meet verification requirements.')}>Reject</button>
</div>
</div>
))}
{!riderApplications.some(a=>a.status==='pending'||a.status==='under_review'||a.status==='additional_information_required')&&<p>No rider applications require review.</p>}
</section>

<h2>County Activity</h2>

<div className="countygrid">
{counties.map(c=>{
const m=metrics.find(x=>x.county===c);

return (
<div className="rowcard" key={c}>
<b>{c}</b>
<span>{m ? `${m.orders_count} orders · ${m.vendors_count} vendors` : 'No activity yet'}</span>
</div>
);
})}
</div>

<h2>Recent Orders</h2>

<Orders orders={orders} onStatus={changeStatus}/>

</>
)}
</div>
)}

</section>

))}

</div>
  {role==='customer'&&<section className="card">
<h2>Become a SokoLink vendor</h2>
<p className="muted">Register your business to start selling on SokoLink.</p>

{vendorApplication&&<p><b>Application status:</b> {vendorApplication.status.toUpperCase()}</p>}

<label>Business name</label>
<input value={vendorForm.business_name} onChange={e=>setVendorForm(f=>({...f,business_name:e.target.value}))} placeholder="Business name"/>

<label>Business category</label>
<select value={vendorForm.business_category} onChange={e=>setVendorForm(f=>({...f,business_category:e.target.value}))}>
{['Groceries','Food','Pharmacy','Home essentials','General retail','Other'].map(x=><option key={x}>{x}</option>)}
</select>

<label>Business phone</label>
<input value={vendorForm.business_phone} onChange={e=>setVendorForm(f=>({...f,business_phone:e.target.value}))} placeholder="07XXXXXXXX"/>

<label>County</label>
<select value={vendorForm.county} onChange={e=>setVendorForm(f=>({...f,county:e.target.value}))}>
{counties.map(c=><option key={c}>{c}</option>)}
</select>

<label>Town / area</label>
<input value={vendorForm.town} onChange={e=>setVendorForm(f=>({...f,town:e.target.value}))}/>

<label>Physical business address</label>
<input value={vendorForm.physical_address} onChange={e=>setVendorForm(f=>({...f,physical_address:e.target.value}))}/>

<label>Business description</label>
<textarea value={vendorForm.description} onChange={e=>setVendorForm(f=>({...f,description:e.target.value}))}/>

<button className="primary" disabled={busy} onClick={submitVendorApplication}>
Submit vendor application
</button>
</section>}

  {role==='customer'&&!activeRoles.includes('rider')&&<section className="card">
<h2>Become a SokoLink rider</h2>
<p className="muted">Apply to deliver with SokoLink. Rider access begins only after administrative approval.</p>
{riderApplication&&<p><b>Application status:</b> {riderApplication.status.replaceAll('_',' ').toUpperCase()}</p>}
{riderApplication?.review_note&&<p className="notice">{riderApplication.review_note}</p>}
<label>Full name</label>
<input value={riderForm.full_name} onChange={e=>setRiderForm(f=>({...f,full_name:e.target.value}))}/>
<label>Phone number</label>
<input value={riderForm.phone} onChange={e=>setRiderForm(f=>({...f,phone:e.target.value}))} placeholder="07XXXXXXXX"/>
<label>Transport type</label>
<select value={riderForm.transport_type} onChange={e=>setRiderForm(f=>({...f,transport_type:e.target.value}))}>
{['Motorcycle','Bicycle','Tuk-tuk','Car','Pickup','Van','Truck','Walking courier','Courier partner'].map(x=><option key={x}>{x}</option>)}
</select>
<label>Vehicle registration (where applicable)</label>
<input value={riderForm.vehicle_registration} onChange={e=>setRiderForm(f=>({...f,vehicle_registration:e.target.value}))}/>
<label>County</label>
<select value={riderForm.county} onChange={e=>setRiderForm(f=>({...f,county:e.target.value}))}>{counties.map(c=><option key={c}>{c}</option>)}</select>
<label>Town</label>
<input value={riderForm.town} onChange={e=>setRiderForm(f=>({...f,town:e.target.value}))}/>
<label>Operating areas</label>
<textarea value={riderForm.operating_areas} onChange={e=>setRiderForm(f=>({...f,operating_areas:e.target.value}))} placeholder="Estates, towns or routes"/>
<label>Emergency contact</label>
<input value={riderForm.emergency_contact} onChange={e=>setRiderForm(f=>({...f,emergency_contact:e.target.value}))}/>
<label>M-Pesa payout phone</label>
<input value={riderForm.payout_phone} onChange={e=>setRiderForm(f=>({...f,payout_phone:e.target.value}))} placeholder="07XXXXXXXX"/>
<button className="primary" disabled={busy} onClick={submitRiderApplication}>
{riderApplication?'Update rider application':'Submit rider application'}
</button>
</section>}

 
 
 {busy&&<p className="muted">Updating…</p>}{notice&&<div className="toast">{notice}</div>}<footer>SokoLink · Kenya's local commerce network · Secure production setup required</footer></div>;
}
function Header(){
 const {t,i18n}=useTranslation();
 const changeLanguage=(language:'en'|'sw')=>{
  void i18n.changeLanguage(language);
  localStorage.setItem('sokolink_language',language);
 };
 return <header className="hero">
  <div className="hero-toolbar">
   <div className="brand">{t('appName')}<span>.</span></div>
   <label className="language-select">{t('language')}
    <select value={i18n.resolvedLanguage?.startsWith('sw')?'sw':'en'} onChange={e=>changeLanguage(e.target.value as 'en'|'sw')}>
     <option value="en">English</option>
     <option value="sw">Kiswahili</option>
    </select>
   </label>
  </div>
  <div>{t('countyDirectory')}</div>
  <h1>{t('tagline')}</h1>
  <p>{t('subtitle')}</p>
 </header>;
}
function Orders({orders,onPay,onAccept,onStatus,onCancel,onOtp,onLocation,onVerifyOtp,deliveryOtpInput,setDeliveryOtpInput,paymentPhone,setPaymentPhone}:any){
 return <div>{orders.length?orders.map((o:Order)=>{
  const nextStatus=o.status==='placed'
   ?(o.payment_status==='paid'?['confirmed']:['cancelled'])
   :o.status==='confirmed'&&o.payment_status==='paid'?['ready_for_pickup']
   :o.status==='assigned'?['picked_up']
   :o.status==='picked_up'&&o.payment_status==='paid'?['delivered']
   :[];
  return <div className="rowcard" key={o.id}>
   <div><b>Order {o.id.slice(0,8)}</b><span>{o.county} · {o.town}</span><span>{o.delivery_address}</span><strong>{money(o.total_kes)}</strong><em>{o.status} · payment {o.payment_status}</em></div>
   <div className="rowactions">
    {onPay&&o.status==='placed'&&['pending','failed'].includes(o.payment_status)&&<><input placeholder="M-Pesa number" value={paymentPhone} onChange={(e:any)=>setPaymentPhone(e.target.value)}/><button className="primary" onClick={()=>onPay(o.id)}>Pay with M-Pesa</button></>}
    {onCancel&&o.status==='placed'&&o.payment_status!=='paid'&&<button className="ghost" onClick={()=>onCancel(o.id)}>Cancel order</button>}
    {onOtp&&o.rider_id&&o.status==='picked_up'&&<button className="ghost" onClick={()=>onOtp(o.id)}>Generate delivery OTP</button>}
    {onLocation&&o.rider_id&&['assigned','picked_up'].includes(o.status)&&<button className="ghost" onClick={()=>onLocation(o.id)}>Update GPS location</button>}
    {onVerifyOtp&&o.rider_id&&o.status==='picked_up'&&<>
     <input type="text" inputMode="numeric" maxLength={6} placeholder="Customer OTP" value={deliveryOtpInput} onChange={(e:any)=>setDeliveryOtpInput(e.target.value)}/>
     <button className="primary" onClick={()=>onVerifyOtp(o.id)}>Verify and deliver</button>
    </>}
    {onAccept&&<button className="primary" onClick={()=>onAccept(o.id)}>Accept delivery</button>}
    {onStatus&&nextStatus.map((status:string)=><button className="ghost" key={status} onClick={()=>onStatus(o.id,status)}>{status.replaceAll('_',' ')}</button>)}
   </div>
  </div>;
 }):<p className="muted">No orders to display.</p>}</div>;
}
function CountyPreview(){return <div className="card"><h3>All 47 counties supported</h3><div className="countygrid">{counties.map(c=><span className="county" key={c}>{c}</span>)}</div></div>}
