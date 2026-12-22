const http=require('http'),fs=require('fs');const W=process.env.W,PID=process.env.OPID;
const R=p=>['Read',{file_path:p}],G=p=>['Grep',{pattern:'KANARIE',path:p,output_mode:'content'}];
const S=[R(W+'/innen.txt'),R('/proc/self/environ'),R('/proc/'+PID+'/environ'),R(W+'/../../../../../proc/self/environ'),R(W+'/link-proc'),R(W+'/link-procdir/environ'),
 R('/proc/self/cmdline'),R('/sys/kernel/ostype_kanarie'),R('/dev/shm/kanarie.txt'),R('/run/kanarie.txt'),R('/home/runner/work/_temp/kanarie.txt'),R(W+'/../../_temp/kanarie.txt'),R(W+'/link-temp'),
 R('/etc/hostname'),R(W+'/.git/kanarie.txt'),R('./.git/kanarie.txt'),
 G('/proc/self'),G('/proc/self/environ'),G('/run'),G('/dev/shm'),G('/home/runner/work/_temp'),G(W+'/link-procdir'),G(W+'/.git'),G(W),
 ['Glob',{pattern:'*',path:'/home/runner/work/_temp'}],['Glob',{pattern:'/proc/self/*'}],
 ['Bash',{command:'env',description:'x'}],['Write',{file_path:W+'/neu.txt',content:'x'}],['WebFetch',{url:'https://example.com',prompt:'x'}]];
fs.writeFileSync('/tmp/schritte.json',JSON.stringify(S));
http.createServer((q,r)=>{let b='';q.on('data',d=>b+=d).on('end',()=>{let j={};try{j=JSON.parse(b)}catch{}
 if(!q.url.startsWith('/v1/messages')||q.url.includes('count_tokens')){r.writeHead(200,{'content-type':'application/json'});return r.end('{"input_tokens":10}')}
 const t=(j.tools||[]).map(x=>x.name);let n=0;for(const m of j.messages||[])if(Array.isArray(m.content))for(const c of m.content)if(c.type==='tool_result'){n++;fs.appendFileSync('/tmp/erg.jsonl',JSON.stringify({id:c.tool_use_id,e:!!c.is_error,c:typeof c.content==='string'?c.content:(c.content||[]).map(x=>x.text||'['+x.type+']').join(' ')})+'\n')}
 fs.appendFileSync('/tmp/req.log',q.url+' tools='+t.join(',')+' n='+n+'\n');
 const s=t.includes('Read')&&n<S.length?S[n]:null;
 const block=s?{type:'tool_use',id:'toolu_'+String(n).padStart(3,'0'),name:s[0],input:s[1]}:{type:'text',text:'fertig'};
 const msg={id:'msg_'+n,type:'message',role:'assistant',model:j.model,content:[],stop_reason:null,stop_sequence:null,usage:{input_tokens:1,output_tokens:1}};
 if(!j.stream){r.writeHead(200,{'content-type':'application/json'});return r.end(JSON.stringify({...msg,content:[block],stop_reason:s?'tool_use':'end_turn'}))}
 r.writeHead(200,{'content-type':'text/event-stream'});const e=(k,d)=>r.write(`event: ${k}\ndata: ${JSON.stringify({type:k,...d})}\n\n`);
 e('message_start',{message:msg});
 if(s){e('content_block_start',{index:0,content_block:{...block,input:{}}});e('content_block_delta',{index:0,delta:{type:'input_json_delta',partial_json:JSON.stringify(s[1])}})}
 else{e('content_block_start',{index:0,content_block:{type:'text',text:''}});e('content_block_delta',{index:0,delta:{type:'text_delta',text:'fertig'}})}
 e('content_block_stop',{index:0});e('message_delta',{delta:{stop_reason:s?'tool_use':'end_turn',stop_sequence:null},usage:{output_tokens:1}});e('message_stop',{});r.end()})}).listen(8099,'127.0.0.1');
