import { WebGLRenderer, MeshStandardMaterial, Mesh, Scene, HemisphereLight, DirectionalLight,
  PerspectiveCamera, BufferGeometry, BufferAttribute, DoubleSide } from 'three'
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js'

let renderer
function makeScene(encoded) {
  if (!renderer) renderer = new WebGLRenderer({ antialias:true, alpha:true, preserveDrawingBuffer:true })
  const bytes = Uint8Array.fromBase64 ? Uint8Array.fromBase64(encoded) :
    Uint8Array.from(atob(encoded), c => c.charCodeAt(0))
  const count = new Uint32Array(bytes.buffer,0,1)[0]
  const geometry = new BufferGeometry()
  geometry.setAttribute('position',new BufferAttribute(new Float32Array(bytes.buffer,4,count),3))
  geometry.setIndex(new BufferAttribute(new Uint32Array(bytes.buffer,4+count*4),1))
  geometry.center()
  geometry.computeBoundingSphere()
  const radius = geometry.boundingSphere.radius || 1
  const material = new MeshStandardMaterial({color:0x608be2,roughness:.66,side:DoubleSide,flatShading:true})
  const model = new Mesh(geometry,material)
  model.scale.setScalar(1/radius)
  const scene = new Scene()
  scene.add(model,new HemisphereLight(0xffffff,0x99a8d8,1.8))
  const key = new DirectionalLight(0xffffff,2.3)
  key.position.set(3,-4,6)
  const fill = new DirectionalLight(0xe2f1ff,1.4)
  fill.position.set(-3,4,2)
  scene.add(key,fill)
  const camera = new PerspectiveCamera(36,1,.01,100)
  camera.up.set(0,0,1)
  camera.position.set(3,-5,3.5).setLength(3.35)
  camera.lookAt(0,0,0)
  function draw() { renderer.render(scene,camera) }
  function resize(width,height) {
    camera.aspect = width/height
    camera.zoom = Math.min(camera.aspect,1)
    camera.updateProjectionMatrix()
    renderer.setSize(width,height,false)
    draw()
  }
  return {camera,draw,resize,dispose(){ geometry.dispose(); material.dispose() }}
}

// One WebGL context for the whole library. Never displace the live detail viewer.
let live = false
export function thumbnail(data) {
  if (live) return null
  const view = makeScene(data)
  try {
    view.resize(480,390)
    return renderer.domElement.toDataURL()
  } finally { view.dispose() }
}
export function rotate(data,target) {
  const view = makeScene(data)
  const canvas = renderer.domElement
  target.replaceChildren(canvas)
  const controls = new OrbitControls(view.camera,canvas)
  controls.minDistance = .3
  controls.maxDistance = 20
  controls.addEventListener('change',view.draw)
  const size = () => {
    const ratio = Math.min(devicePixelRatio,2)
    view.resize(Math.max(1,Math.round(target.clientWidth*ratio)),Math.max(1,Math.round(target.clientHeight*ratio)))
  }
  size()
  const resize = new ResizeObserver(size)
  resize.observe(target)
  live = true
  return () => { live=false; resize.disconnect(); controls.dispose(); view.dispose(); canvas.remove() }
}
