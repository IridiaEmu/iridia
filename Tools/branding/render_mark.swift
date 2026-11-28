// SPDX-License-Identifier: GPL-2.0-or-later
//
// The app's still cube (Common/Assets.xcassets/IridiaMark), rendered on a Mac from a copy of
// IridiaCube.makeScene (same material and shader), and the room the glass reflects (IridiaCubeRoom).
// Re-run both after changing either there:
//   swift Tools/branding/render_mark.swift Source/iOS/App/Common/Assets.xcassets/IridiaMark.imageset/IridiaMark.png 512
//   swift Tools/branding/render_mark.swift Source/iOS/App/Common/Assets.xcassets/IridiaCubeRoom.imageset/IridiaCubeRoom.png --room

import AppKit
import Metal
import SceneKit
enum IridiaCube {
  static func makeScene() -> (scene: SCNScene, cube: SCNNode, camera: SCNNode) {
    let scene = SCNScene()
    scene.background.contents = NSColor.clear

    let box = SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0.11)
    box.chamferSegmentCount = 12
    box.materials = [glassMaterial]
    let cube = SCNNode(geometry: box)
    cube.eulerAngles = SCNVector3(0, 0.14, 0)
    scene.rootNode.addChildNode(cube)

    let cam = SCNNode()
    cam.camera = SCNCamera()
    cam.camera!.fieldOfView = 28
    cam.position = SCNVector3(2.25, 1.95, 2.55)
    cam.look(at: SCNVector3(0, 0, 0))
    scene.rootNode.addChildNode(cam)
    return (scene, cube, cam)
  }

  static let glassMaterial: SCNMaterial = {
    let m = SCNMaterial()
    m.lightingModel = .constant
    m.diffuse.contents = NSColor.black
    m.isDoubleSided = false
    m.setValue(SCNMaterialProperty(contents: studioPanorama), forKey: "envMap")
    m.shaderModifiers = [.fragment: glassShader]
    return m
  }()

  /// A dark violet room with three soft light strips (equirectangular), for reflections and refraction.
  static let studioPanorama: CGImage = {
    let size = CGSize(width: 1024, height: 512)
    let ctx = CGContext(data: nil, width: 1024, height: 512, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: 512); ctx.scaleBy(x: 1, y: -1)
    func C(_ r: CGFloat,_ g: CGFloat,_ b: CGFloat) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: 1) }
    let room = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                          colors: [C(0.03,0.02,0.08), C(0.16,0.10,0.34), C(0.04,0.03,0.10)] as CFArray, locations: [0, 0.5, 1])!
    ctx.drawLinearGradient(room, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
    func strip(_ rect: CGRect, _ color: CGColor) {
      ctx.saveGState(); ctx.setShadow(offset: .zero, blur: 20, color: color); ctx.setFillColor(color); ctx.fill(rect); ctx.restoreGState()
    }
    strip(CGRect(x: 130, y: 512 - 395, width: 260, height: 75), C(1,1,1))
    strip(CGRect(x: 690, y: 512 - 425, width: 60, height: 165), C(0.6,0.85,1))
    strip(CGRect(x: 450, y: 512 - 245, width: 180, height: 30), C(1,0.75,0.95))
    return ctx.makeImage()!
  }()

  static let glassShader = """
  #pragma arguments
  texture2d<float> envMap;
  #pragma declaration
  inline float3 iridiaPano(texture2d<float> t, float3 d) {
    constexpr sampler smp(filter::linear, address::repeat);
    float2 uv = float2(atan2(d.z, d.x) / 6.28318 + 0.5, acos(clamp(d.y, -1.0, 1.0)) / 3.14159);
    return t.sample(smp, uv).rgb;
  }
  #pragma body
  float4x4 inv = scn_frame.inverseViewTransform;
  float3 n = normalize((inv * float4(normalize(_surface.normal), 0.0)).xyz);
  float3 v = normalize((inv * float4(normalize(_surface.view), 0.0)).xyz);
  float ndv = clamp(dot(n, v), 0.0, 1.0);
  float f = 0.04 + 0.96 * pow(1.0 - ndv, 5.0);
  float4x4 toObj = scn_node.inverseModelViewTransform;
  float3 pO = (toObj * float4(_surface.position, 1.0)).xyz;
  float3 nO = normalize((toObj * float4(normalize(_surface.normal), 0.0)).xyz);
  float3 vO = normalize((toObj * float4(normalize(_surface.view), 0.0)).xyz);
  float3 col = float3(0.0);
  float inner = 0.0;
  float iors[3] = {1.47, 1.51, 1.56};
  for (int k = 0; k < 3; k++) {
    float3 d = refract(-vO, nO, 1.0 / iors[k]);
    float3 sd = sign(d);
    float3 tm = (sd * 0.5 - pO) / select(d, float3(1e-5) * sd, abs(d) < float3(1e-5));
    float t = min(tm.x, min(tm.y, tm.z));
    float3 pe = pO + d * max(t, 0.0);
    float3 ne = (t == tm.x) ? float3(sd.x, 0, 0) : ((t == tm.y) ? float3(0, sd.y, 0) : float3(0, 0, sd.z));
    float3 dOut = refract(d, -ne, iors[k]);
    if (dot(dOut, dOut) < 1e-6) dOut = reflect(d, -ne);
    float3 dW = normalize((scn_node.modelTransform * float4(dOut, 0.0)).xyz);
    col[k] = iridiaPano(envMap, dW)[k];
    if (k == 1) {
      float3 ap = abs(pe);
      float mx = max(ap.x, max(ap.y, ap.z)), mn = min(ap.x, min(ap.y, ap.z));
      inner = smoothstep(0.36, 0.47, ap.x + ap.y + ap.z - mx - mn);
    }
  }
  float3 refl = iridiaPano(envMap, reflect(-v, n));
  float3 film = 0.5 + 0.5 * cos(6.2831 * (float3(0.0, 0.33, 0.67) + 2.0 * (1.0 - ndv) + 0.1));
  float edge = pow(1.0 - ndv, 2.0);
  float3 c = col * float3(0.74, 0.68, 1.0) * (1.0 - f) + refl * f * 1.6 + film * edge * 0.35
           + inner * (float3(0.55, 0.50, 1.0) * 0.30 + film * 0.12);
  _output.color = float4(c, 1.0);
  """

}
if CommandLine.arguments.count > 2 && CommandLine.arguments[2] == "--room" {
  let rep = NSBitmapImageRep(cgImage: IridiaCube.studioPanorama)
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
  exit(0)
}
let size = Int(CommandLine.arguments[2])!
let (scene, _, cam) = IridiaCube.makeScene()
let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
renderer.scene = scene
renderer.pointOfView = cam
let img = renderer.snapshot(atTime: 0, with: CGSize(width: size, height: size), antialiasingMode: .multisampling4X)
let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let rep = NSBitmapImageRep(cgImage: cg)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
print(cg.width, cg.height, cg.alphaInfo.rawValue)
