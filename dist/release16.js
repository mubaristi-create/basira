/* Native alarms are independent of the WebView lifecycle. Web retains its foreground fallback. */
const v16Words={widgets:['Ekran vidcetləri','Ekran widget’ları','Виджеты экрана','Screen widgets','أدوات الشاشة'],mosques:['Yaxınlıqdakı məscidlər','Yakındaki camiler','Мечети рядом','Nearby mosques','المساجد القريبة'],permission:['Azan icazələrini aç','Ezan izinlerini aç','Разрешения азана','Allow adhan alarms','السماح بتنبيهات الأذان'],test:['10 saniyə sonra sına','10 saniye sonra dene','Проверить через 10 секунд','Test in 10 seconds','اختبار بعد ١٠ ثوانٍ'],ready:['Növbəti azan','Sonraki ezan','Следующий азан','Next adhan','الأذان التالي'],preparing:['Vaxtlar hazırlanır…','Vakitler hazırlanıyor…','Загрузка расписания…','Preparing schedule…','جارٍ إعداد المواقيت…'],required:['Bildiriş və dəqiq alarm icazəsi lazımdır.','Bildirim ve kesin alarm izni gerekiyor.','Нужны уведомления и точные будильники.','Notifications and exact alarm permission are required.','يلزم إذن الإشعارات والمنبهات الدقيقة.'],background:['APK-da tətbiq bağlı olduqda da səslənir. Aşağıda vaxtları seçin və icazələri açın.','APK kapalıyken de çalar. Vakitleri seçip izinleri açın.','В APK работает и при закрытом приложении. Выберите намазы и разрешите будильники.','In the APK, works with the app closed. Choose prayer times and grant permissions.','في APK يعمل والتطبيق مغلق. اختر الصلوات وامنح الأذونات.'],widgetHint:['1. Duanı seçin. 2. “Ana ekrana dua əlavə et” düyməsinə toxunun. 3. Telefonun pəncərəsində təsdiqləyin. Alternativ: ana ekranda boş yerə uzun basın → Vidcetlər → SHAMS.','1. Duayı seçin. 2. Ana ekrana ekle’ye dokunun. 3. Telefonda onaylayın. Alternatif: ana ekrana uzun basın → Widget’lar → SHAMS.','1. Выберите дуа. 2. Нажмите «Добавить виджет». 3. Подтвердите. Или удерживайте главный экран → Виджеты → SHAMS.','1. Choose a dua. 2. Tap Add dua widget. 3. Confirm on your phone. Alternatively, long-press your home screen → Widgets → SHAMS.','١. اختر دعاء. ٢. اضغط إضافة أداة دعاء. ٣. أكد على الهاتف. أو اضغط مطولاً على الشاشة الرئيسية ← الأدوات ← SHAMS.']};
function v16(k){return v16Words[k]?.[['az','tr','ru','en','ar'].indexOf(lang())]||v16Words[k]?.[0]||k}
v16Words.otherReminders=['Dua və oruc üçün digər xatırlatmalar tətbiq açıq olduqda işləyir.','Diğer dua ve oruç hatırlatmaları uygulama açıkken çalışır.','Другие напоминания о дуа и посте работают при открытом приложении.','Other dua and fasting reminders work while the app is open.','تعمل تذكيرات الدعاء والصيام الأخرى والتطبيق مفتوح.'];
let nativeAdhanSignature='';
function syncNativeAdhan(){if(!window.ShamsAndroid?.configureAdhan)return;const p=place(),c=prayerCalculation(),value=JSON.stringify({enabled:read('shams-azan-enabled',false),latitude:p.latitude,longitude:p.longitude,timezone:p.timezone||'UTC',method:c.method??13,school:c.school??0,locale:lang(),prayers:names.map((_,i)=>!!settings[i]),names:names.map(n=>tr(n))});if(value!==nativeAdhanSignature){window.ShamsAndroid.configureAdhan(value);nativeAdhanSignature=value}}
function paintNativeAdhan(){const box=document.querySelector('#nativeAdhanStatus');if(!box)return;try{const s=JSON.parse(window.ShamsAndroid.adhanStatus());box.textContent=!s.enabled?'':!s.exact||!s.notifications?v16('required'):s.next?v16('ready')+': '+new Date(s.next).toLocaleString(lang(),{timeZone:place().timezone}):s.error?pw('retry'):v16('preparing')}catch{box.textContent=v16('required')}}
function nativeAdhanPermissions(){window.ShamsAndroid?.requestAdhanPermissions()}
function nativeAdhanTest(){const ok=window.ShamsAndroid?.testAdhan();toast(ok?v16('test'):v16('required'))}
let iosAdhanRequest=0;
let iosAdhanSelection;
async function syncIOSAdhan(){
 const bridge=window.webkit?.messageHandlers?.shamsAdhan;
 if(!bridge)return;
 iosAdhanSelection??=read('shams-ios-schedule-key','');
 const seq=++iosAdhanRequest,p=place(),params=prayerParams(p),zone=p.timezone;
 const flags=names.map((_,i)=>!!settings[i]),enabled=read('shams-azan-enabled',false);
 const selection=JSON.stringify([params.toString(),flags,enabled,lang()]);
 if(!enabled||!zone||!flags.some(Boolean)){bridge.postMessage({action:'schedule',events:[]});iosAdhanSelection=selection;save('shams-ios-schedule-key',selection);return}
 if(selection!==iosAdhanSelection){bridge.postMessage({action:'schedule',events:[]});iosAdhanSelection=selection;save('shams-ios-schedule-key',selection)}
 const today=placeToday();
 const last=new Date(today.getFullYear(),today.getMonth(),today.getDate()+10,12);
 const months=[today,last].filter((date,i)=>i===0||date.getMonth()!==today.getMonth());
 try{
  const calendars=await Promise.all(months.map(async date=>{
   const response=await fetch(`https://api.aladhan.com/v1/calendar/${date.getFullYear()}/${date.getMonth()+1}?${params}`,{signal:AbortSignal.timeout(15000)});
   const json=await response.json();
   if(!response.ok||json.code!==200||!Array.isArray(json.data))throw Error('Prayer calendar unavailable');
   return json.data;
  }));
  if(seq!==iosAdhanRequest)return;
  const now=Date.now(),events=[];
  for(const row of calendars.flat()){
   const [d,m,y]=row.date.gregorian.date.split('-'),ymd=`${y}-${m}-${d}`;
   if(ymd<key(today)||ymd>key(last))continue;
   ['Fajr','Dhuhr','Asr','Maghrib','Isha'].forEach((name,i)=>{
    const at=zonedInstant(ymd,row.timings[name]?.slice(0,5),zone);
    if(flags[i]&&at>now)events.push({id:`${ymd}-${i}`,title:`SHAMS · ${tr(names[i])}`,at});
   });
  }
  if(events.length)bridge.postMessage({action:'schedule',events});
 }catch{ /* Keep the last successful schedule while offline. */ }
}
function initializeIOSAdhan(){
 const bridge=window.webkit?.messageHandlers?.shamsAdhan;
 if(!bridge)return;
 const iosNote=['iOS növbəti 11 gün üçün sistem bildirişlərini planlaşdırır. Cədvəli yeniləmək üçün tətbiqi açın.','iOS sonraki 11 günün bildirimlerini planlar. Takvimi yenilemek için uygulamayı açın.','iOS планирует уведомления на 11 дней. Откройте приложение для обновления.','iOS schedules system alerts for the next 11 days. Open the app to refresh the schedule.','يجدول iOS التنبيهات لأحد عشر يومًا. افتح التطبيق لتحديث الجدول.'];
 updateWords.masterNote=iosNote;
 const allow=()=>bridge.postMessage({action:'permission'});
 const card=azanCard;azanCard=()=>card().replace('</section>',`<button class="secondarybtn" onclick="requestNotices()">${v16('permission')}</button></section>`);
 requestNotices=allow;
 checkAzanTime=()=>{};
 const enable=setAzanEnabled;setAzanEnabled=on=>{
  enable(on);
  if(on&&!names.some((_,i)=>settings[i])){names.forEach((_,i)=>settings[i]=true);save('nur-settings',settings);render()}
  syncIOSAdhan();
  if(on)allow();
 };
 setNotice=(k,v)=>{settings[k]=v;save('nur-settings',settings);syncIOSAdhan()};
 const loader=loadTimes;loadTimes=(...args)=>{const result=loader(...args);syncIOSAdhan();return result};
 document.addEventListener('visibilitychange',()=>{if(!document.hidden)syncIOSAdhan()});
 syncIOSAdhan();
}
function initializeRelease16(){
 extra.push(['mosques','⌖',v16('mosques')]);for(const item of extra)if(item[0]==='mobile'){item[0]='widgets';item[2]=v16('widgets')}
 uiMap.set('Bayram namazları',swWords.special);uiMap.set('Ekran vidcetləri',v16Words.widgets);uiMap.set('Yaxınlıqdakı məscidlər',v16Words.mosques);routeIconNames.widgets='phone';routeIconNames.mosques='location';
 const widgetPage=localizedMobilePage;localizedMobilePage=function(){return widgetPage().replace('<div class="screen-actions">',`<p class="widget-steps">${window.ShamsAndroid?v16('widgetHint'):up('webNote')}</p><div class="screen-actions">`).replace(up('screen'),v16('widgets'))};
 if(window.ShamsAndroid?.configureAdhan){const notifications=compactNotificationsPage;compactNotificationsPage=function(){return notifications().replace(tr('Xatırlatmalar yalnız tətbiq açıq və brauzer icazəsi verildiyi müddətdə işləyir. Bağlı tətbiq üçün fon bildirişləri dəstəklənmir.'),v16('background')+' '+v16('otherReminders')).replace('onclick="requestNotices()"','onclick="nativeAdhanPermissions()"').replace(tr('Brauzer bildirişlərinə icazə ver'),v16('permission'))};updateWords.masterNote=v16Words.background;const base=azanCard;azanCard=function(){return base().replace('</section>',`<div class="native-adhan-status"><small id="nativeAdhanStatus" role="status"></small><div class="native-adhan-actions"><button class="secondarybtn" onclick="nativeAdhanPermissions()">${v16('permission')}</button><button class="secondarybtn" onclick="nativeAdhanTest()">${v16('test')}</button></div></div></section>`)};checkAzanTime=()=>{};const enable=setAzanEnabled;setAzanEnabled=function(on){enable(on);if(on&&!names.some((_,i)=>settings[i])){names.forEach((_,i)=>settings[i]=true);save('nur-settings',settings)}syncNativeAdhan();if(on)nativeAdhanPermissions();paintNativeAdhan()};setNotice=function(k,v){settings[k]=v;save('nur-settings',settings);syncNativeAdhan();paintNativeAdhan()};setInterval(()=>{syncNativeAdhan();paintNativeAdhan()},1500);syncNativeAdhan();}
 initializeIOSAdhan();
 if(!window.SHAMS_IOS_FREE)initializeNativeStore();
}

async function drawShamsWordmark(c,x,y,width,color){const img=new Image();img.src='icons/shams-wordmark.png';await img.decode();const mask=document.createElement('canvas');mask.width=img.naturalWidth;mask.height=img.naturalHeight;const m=mask.getContext('2d');m.drawImage(img,0,0);m.globalCompositeOperation='source-in';m.fillStyle=color;m.fillRect(0,0,mask.width,mask.height);c.drawImage(mask,x,y,width,width*mask.height/mask.width)}
