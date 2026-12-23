const fs=require('fs'),path=require('path'); const dir=process.env.FAKE_DIR, a=process.argv.slice(2);
fs.appendFileSync(path.join(dir,'calls.log'), a.join(' ')+'\n');
if(a[0]==='--version'){console.log('aws-cli/2.99.0 Python/3');process.exit(0);}
const st=JSON.parse(fs.existsSync(path.join(dir,'state.json'))?fs.readFileSync(path.join(dir,'state.json'),'utf8'):'{"instances":[],"ips":[],"keys":[],"snaps":[],"ports":{},"budgets":[]}');
const save=()=>fs.writeFileSync(path.join(dir,'state.json'),JSON.stringify(st));
const out=o=>{console.log(JSON.stringify(o));save();process.exit(0);};
const opt=n=>{const i=a.indexOf(n);return i<0?undefined:a[i+1];};
const list=n=>{const i=a.indexOf(n);const r=[];for(let j=i+1;j<a.length&&!a[j].startsWith('--');j++)r.push(a[j]);return r;};
const [svc,cmd]=a;
if(process.env.FAKE_DENY===cmd){console.error('An error occurred (AccessDeniedException): User: arn:aws:iam::123456789012:user/x key '+'AKIA'+'ABCDEFGHIJKLMNOP'+' is not authorized');process.exit(254);}
if(process.env.FAKE_EMPTY===cmd){process.exit(0);}
if(process.env.FAKE_IGNORE===cmd){out({});}
if(cmd==='get-caller-identity') out({Account:'123456789012',Arn:process.env.FAKE_ROOT?'arn:aws:iam::123456789012:root':'arn:aws:iam::123456789012:user/fixkaro-ops'});
if(cmd==='get-bundles') out({bundles:[{bundleId:'small_3_1',ramSizeInGb:2,diskSizeInGb:60,price:12},{bundleId:'nano_3_1',ramSizeInGb:0.5,diskSizeInGb:20,price:5}]});
if(cmd==='get-blueprints') out({blueprints:[{blueprintId:'ubuntu_24_04'}]});
if(cmd==='get-instances') out({instances:st.instances});
if(cmd==='get-static-ips') out({staticIps:st.ips});
if(cmd==='get-key-pairs') out({keyPairs:st.keys});
if(cmd==='get-instance-port-states') out({portStates:st.ports[opt('--instance-name')]||[]});
if(cmd==='import-key-pair'){const f=opt('--public-key-base64').replace('file://','');if(!/^ssh-rsa /.test(fs.readFileSync(f,'utf8')))process.exit(3);st.keys.push({name:opt('--key-pair-name')});out({});}
if(cmd==='create-instances'){const n=opt('--instance-names');st.instances.push({name:n,state:{name:'running'},bundleId:opt('--bundle-id'),blueprintId:opt('--blueprint-id'),tags:[{key:'fixkaro',value:'managed'}],isStaticIp:false,addOns:[{name:'AutoSnapshot',status:'Enabled'}]});st.ports[n]=[{fromPort:22,toPort:22,protocol:'tcp',state:'open',cidrs:['0.0.0.0/0'],ipv6Cidrs:[]},{fromPort:80,toPort:80,protocol:'tcp',state:'open',cidrs:['0.0.0.0/0']}];out({});}
if(cmd==='put-instance-public-ports'){if(process.env.FAKE_FW_IGNORE)out({});st.ports[opt('--instance-name')]=list('--port-infos').map(s=>{const m=Object.fromEntries(s.split(',').map(x=>x.split('=')));return{fromPort:+m.fromPort,toPort:+m.toPort,protocol:m.protocol,state:'open',cidrs:[m.cidrs],ipv6Cidrs:[]};});out({});}
if(cmd==='enable-add-on') out({});
if(cmd==='allocate-static-ip'){st.ips.push({name:opt('--static-ip-name'),ipAddress:'13.200.0.10',isAttached:false});out({});}
if(cmd==='attach-static-ip'){const ip=st.ips.find(i=>i.name===opt('--static-ip-name'));ip.isAttached=true;ip.attachedTo=opt('--instance-name');st.instances.find(i=>i.name===ip.attachedTo).isStaticIp=true;out({});}
if(cmd==='create-instance-snapshot'){st.snaps.push({name:opt('--instance-snapshot-name'),state:process.env.FAKE_SNAP||'available'});out({});}
if(cmd==='get-instance-snapshots') out({instanceSnapshots:st.snaps});
if(cmd==='delete-instance'){st.instances=st.instances.filter(i=>i.name!==opt('--instance-name'));out({});}
if(cmd==='release-static-ip'){st.ips=st.ips.filter(i=>i.name!==opt('--static-ip-name'));out({});}
if(cmd==='describe-budgets'&&process.env.FAKE_NO_EMPTY_LIST&&!st.budgets.length) process.exit(0);
if(cmd==='describe-budgets') out({Budgets:st.budgets});
if(cmd==='describe-notifications-for-budget') out({Notifications:(st.notes||[]).map(n=>n.Notification)});
if(cmd==='describe-subscribers-for-notification'){const q=Object.fromEntries(opt('--notification').split(',').map(x=>x.split('=')));const n=(st.notes||[]).find(n=>n.Notification.NotificationType===q.NotificationType&&n.Notification.Threshold===+q.Threshold);out({Subscribers:n?n.Subscribers:[]});}
if(cmd==='create-budget'){const b=JSON.parse(fs.readFileSync(opt('--budget').replace('file://',''),'utf8'));const n=JSON.parse(fs.readFileSync(opt('--notifications-with-subscribers').replace('file://',''),'utf8'));if(n.length!==3||!Array.isArray(n[0].Subscribers))process.exit(4);st.budgets.push(b);st.notes=n;out({});}
console.error('unknown '+a.join(' '));process.exit(9);
