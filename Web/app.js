import { thumbnail, rotate } from './render.js'
const $ = id => document.getElementById(id)
const shapes = {
  open:'M3 18V5a1 1 0 0 1 1-1h5l2 3h8a2 2 0 0 1 2 2v2M3 19l3-8h16l-3 9H4Z',
  folder:'M3 18V5a1 1 0 0 1 1-1h5l2 3h8a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z',
  search:'M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0M15 15l6 6',
  sort:'M4 6h11M4 11h8M4 16h5M18 9v12m-3-3 3 3 3-3',
  refresh:'M20 10a8 8 0 1 0 0 5m0-11v6h-6',
  grid:'M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h7v7h-7z',
  trash:'M3 6h18M9 6V3h6v3M5 6l1 15h12l1-15M10 10v7m4-7v7',
  left:'M15 5l-7 7 7 7', right:'M9 5l7 7-7 7',
  cube:'M3 7l9-5 9 5v10l-9 5-9-5ZM3 7l9 5 9-5m-9 5v10',
  finder:'M9 4H4v16h16v-5M12 12l9-9m-7 0h7v7',
  check:'M5 12l4 4L19 6', layers:'M2 7l10-5 10 5-10 5ZM2 12l10 5 10-5M2 17l10 5 10-5'
}
const svg = name => '<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.8"><path d="'+shapes[name]+'"/></svg>'
document.querySelectorAll('[data-i]').forEach(i => i.innerHTML=svg(i.dataset.i))
const el = (tag,content,cls) => {
  const node=document.createElement(tag)
  if (content) node.textContent=content
  if (cls) node.className=cls
  return node
}
const icon = name => { const i=el('i'); i.innerHTML=svg(name); return i }
const call = (op,values={}) => window.webkit.messageHandlers.manager.postMessage({op,...values})
const date = new Intl.DateTimeFormat('en',{month:'short',day:'numeric',year:'numeric'})
const bytes = n => {
  let i=0
  while (n>=1000 && i<4) { i++; n/=1000 }
  return Number(n.toFixed(n<10?2:1))+' '+['B','KB','MB','GB','TB'][i]
}
const total = list => bytes(list.reduce((sum,f)=>sum+f.size,0))
const compare = new Intl.Collator(undefined,{numeric:true,sensitivity:'base'}).compare
const loading = () => el('div','','loader')
function missing() {
  const node = el('div','', 'missing')
  node.append(icon('cube'),el('span','Preview unavailable'))
  return node
}
let library, files=[], folder='', selecting=false, selection=new Set(), busy=false
let current=null, revision=0, dispose, timer, detailLabels=[]
function notify(text,duration=3400) {
  clearTimeout(timer)
  $('notice').textContent=text
  $('notice').hidden=false
  timer=setTimeout(()=>$('notice').hidden=true,duration)
}
window.addEventListener('unhandledrejection',e=>notify(e.reason.message || String(e.reason)))
async function load(op) {
  if (busy) return
  busy=true
  $('busy').hidden=false
  try {
    const result=await call(op)
    if (!result.files) return
    close()
    cache.clear()
    library=result
    if (op==='open') { folder=''; $('search').value='' }
    selecting=false
    selection.clear()
    $('welcome').hidden=true
    $('library').hidden=false
    $('warning').hidden=!library.errors
    $('warning').textContent=library.errors+' paths could not be read.'
    sidebar()
    gallery()
  } finally { busy=false; $('busy').hidden=true }
}
function sidebar() {
  $('rootName').textContent=library.title
  $('rootName').title=library.root
  const groups=new Map([['',library.files.length]])
  for (const f of library.files) {
    const parts=f.path.split('/')
    for (let i=1;i<parts.length;i++) {
      const key=parts.slice(0,i).join('/')
      groups.set(key,(groups.get(key)||0)+1)
    }
  }
  if (!groups.has(folder)) folder=''
  $('folders').replaceChildren()
  for (const key of [...groups.keys()].sort(compare)) {
    const btn=el('button')
    const parts=key.split('/')
    btn.append(icon(key?'folder':'grid'),el('span',key?parts.at(-1):'All models'),el('small',String(groups.get(key))))
    btn.title=key || library.root
    btn.style.paddingLeft=10+Math.min(4,parts.length-1)*13+'px'
    btn.classList.toggle('active',folder===key)
    btn.onclick=()=>{
      folder=key
      $('search').value=''
      $('folders').querySelector('.active')?.classList.remove('active')
      btn.classList.add('active')
      gallery()
    }
    $('folders').append(btn)
  }
}

// Keep only nearby thumbnails decoded and bound parallel archive reads.
const cache=new Map(), waiting=new Set()
let active=0
const observer=new IntersectionObserver(entries=>{
  for (const {target,isIntersecting} of entries) {
    if (isIntersecting && target.isConnected) waiting.add(target)
    else {
      waiting.delete(target)
      target.querySelector('img')?.remove()
    }
  }
  pump()
},{root:$('scroll'),rootMargin:'300px'})
function pump() {
  if (current || busy && !library) return
  while (waiting.size && active<3) {
    const art=waiting.values().next().value
    waiting.delete(art)
    if (!art.isConnected || art.dataset.loading) continue
    art.dataset.loading='1'
    active++
    fill(art).finally(()=>{ active--; delete art.dataset.loading; pump() })
  }
}
async function fill(art) {
  const id=art.dataset.id
  let pic=cache.get(id)
  try {
    if (!pic) {
      pic=await call('preview',{id,index:-1})
      if (!pic.image && art.isConnected) {
        const {data}=await call('mesh',{id})
        if (data && current) { waiting.add(art); return }
        if (data) pic={image:thumbnail(data)}
      }
    }
  } catch { pic={} }
  if (!art.isConnected) return
  if (cache.size>=100) cache.delete(cache.keys().next().value)
  cache.set(id,pic)
  if (!pic.image) return art.replaceChildren(missing())
  const img=el('img')
  img.alt=''
  img.src=pic.image
  if (pic.labels?.[pic.index]==='Cover' && pic.plates) img.className='photo'
  art.replaceChildren(img)
  if (pic.plates>1) {
    const badge=el('span',String(pic.plates),'plates')
    badge.prepend(icon('layers'))
    badge.title=pic.plates+' plates'
    art.append(badge)
  }
}
function gallery(reset=true) {
  observer.disconnect()
  waiting.clear()
  const query=$('search').value.toLowerCase().trim()
  const sort=$('sort').value
  files=library.files.filter(f=>(!folder || f.path.startsWith(folder+'/')) && f.path.toLowerCase().includes(query))
  files.sort((a,b)=>({new:b.modified-a.modified,old:a.modified-b.modified,big:b.size-a.size,small:a.size-b.size}[sort]
    || compare(a.name,b.name) || compare(a.path,b.path)))
  const visible=new Set(files.map(f=>f.id))
  for (const id of selection) if (!visible.has(id)) selection.delete(id)
  $('heading').textContent=folder.split('/').at(-1)||'All models'
  $('heading').title=folder||library.root
  $('summary').textContent=files.length+' '+(files.length===1?'file':'files')+'  ·  '+total(files)
  $('empty').hidden=!!files.length
  $('empty').querySelector('h2').textContent=query?'No matches':'No 3MF files found'
  $('empty').querySelector('p').textContent=query?'Try a different search.':'Choose another folder or refresh to scan again.'
  const cards=files.map(f=>{
    const btn=el('button','','card')
    btn.title=f.path
    btn.dataset.id=f.id
    const art=el('div','','art')
    art.dataset.id=f.id
    art.append(loading())
    const check=el('span','','check')
    check.title='Select model'
    check.append(icon('check'))
    btn.append(check,art,el('b',f.name),el('small',bytes(f.size)+'  ·  '+date.format(f.modified)))
    btn.onclick=e=>{
      if (selecting || check.contains(e.target) || e.metaKey) {
        selecting=true
        if (selection.has(f.id)) selection.delete(f.id)
        else selection.add(f.id)
        update()
      } else detail(f)
    }
    observer.observe(art)
    return btn
  })
  $('gallery').replaceChildren(...cards)
  if (reset) $('scroll').scrollTop=0
  update()
}
function update() {
  $('gallery').classList.toggle('selecting',selecting)
  $('select').textContent=selecting?'Done':'Select'
  $('select').classList.toggle('primary',selecting)
  $('bulk').hidden=!selecting
  $('all').textContent=selection.size===files.length?'Deselect all':'Select all'
  $('chosen').textContent=selection.size+' selected  ·  '+total(files.filter(f=>selection.has(f.id)))
  $('trashMany').disabled=!selection.size
  for (const card of $('gallery').children) {
    card.classList.toggle('sel',selection.has(card.dataset.id))
    card.setAttribute('aria-pressed',selection.has(card.dataset.id))
  }
}
function clearStage() {
  revision++
  dispose?.()
  dispose=null
  $('stage').replaceChildren(loading())
}
function close() {
  clearStage()
  $('detail').hidden=true
  $('library').inert=false
  if (current) document.querySelector('.card[data-id="'+current.id+'"]')?.focus({preventScroll:true})
  current=null
  pump()
}
async function detail(file,index=0) {
  if (!file) return
  if (current!==file) detailLabels=[]
  current=file
  clearStage()
  const ticket=revision
  $('detail').hidden=false
  $('library').inert=true
  const i=files.indexOf(file)
  $('position').textContent=(i+1)+' of '+files.length
  $('prev').disabled=i===0
  $('next').disabled=i===files.length-1
  $('file').textContent=file.name
  $('bytes').textContent=bytes(file.size)
  $('modified').textContent=date.format(file.modified)
  $('path').textContent=library.root+'/'+file.path.split('/').slice(0,-1).join('/')
  $('tabs').replaceChildren()
  try {
    const pic=index<0 ? cache.get(file.id)||{} : await call('preview',{id:file.id,index})
    if (ticket!==revision) return
    if (pic.labels) detailLabels=pic.labels
    const labels=detailLabels
    const showModel=index<0 || !pic.image
    const tab=(title,n)=>{
      const button=el('button',title)
      button.classList.toggle('active',showModel?n===-1:n===pic.index)
      button.onclick=()=>detail(file,n)
      $('tabs').append(button)
    }
    labels.forEach(tab)
    tab('3D view',-1)
    if (showModel) {
      const {data}=await call('mesh',{id:file.id})
      if (ticket!==revision) return
      if (!data) throw Error()
      dispose=rotate(data,$('stage'))
      $('stage').title='Drag to rotate · Scroll to zoom'
    } else {
      const img=el('img')
      img.src=pic.image
      img.alt=file.name
      $('stage').title=''
      $('stage').replaceChildren(img)
    }
  } catch { if (ticket===revision) $('stage').replaceChildren(missing()) }
}
function step(n) {
  const file=files[files.indexOf(current)+n]
  if (file) detail(file)
}
async function trash() {
  if (busy || !(current || selection.size)) return
  busy=true
  try {
    const {removed,errors}=await call('trash',{ids:current?[current.id]:[...selection]})
    if (removed.length) {
      const i=files.indexOf(current)
      for (const id of removed) { cache.delete(id); selection.delete(id) }
      const deleted=new Set(removed)
      library.files=library.files.filter(f=>!deleted.has(f.id))
      if (i<0) selecting=!!selection.size
      const before=folder
      sidebar()
      gallery(false)
      if (i>=0) {
        if (files.length && before===folder) detail(files[Math.min(i,files.length-1)])
        else close()
      }
      notify(removed.length+' '+(removed.length===1?'file':'files')+' moved to Trash')
    }
    if (errors?.length) notify(errors.length+' could not be moved.\n'+errors.slice(0,3).join('\n'),9000)
  } finally { busy=false }
}
document.querySelectorAll('.open').forEach(button=>button.onclick=()=>load('open'))
$('refresh').onclick=()=>load('refresh')
$('sort').onchange=$('search').oninput=()=>gallery()
$('scale').oninput=()=>document.documentElement.style.setProperty('--tile',$('scale').value+'px')
$('select').onclick=()=>{ selecting=!selecting; selection.clear(); update() }
$('all').onclick=()=>{ selection=selection.size===files.length?new Set():new Set(files.map(f=>f.id)); update() }
$('reveal').onclick=()=>call('reveal',{id:current.id})
$('trash').onclick=$('trashMany').onclick=trash
$('back').onclick=close
$('prev').onclick=()=>step(-1)
$('next').onclick=()=>step(1)
window.command=key=>{
  if (busy) return
  if (key==='o') load('open')
  if (!library) return
  if (key==='r') load('refresh')
  if (key==='f') { close(); $('search').focus(); $('search').select() }
  if (key==='\b' && document.activeElement!==$('search')) trash()
}
document.addEventListener('keydown',e=>{
  if (busy) return
  if (e.key==='Escape') {
    if (current) close()
    else if (selecting) $('select').click()
  } else if (current && e.key==='ArrowLeft') step(-1)
  else if (current && e.key==='ArrowRight') step(1)
})
