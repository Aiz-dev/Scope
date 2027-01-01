import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Existing artwork resource conversion: no generative redraw. In the sRGB
// master, the dark backing is B≈27 and the paper faces are much brighter.
// Keep solid paper pixels, extract only the antialiased silhouette, and
// preserve each platform icon's original external alpha geometry.
let args = CommandLine.arguments
precondition(args.count == 4, "usage: source.png output.png transparent|icon")
let source = URL(fileURLWithPath: args[1]), destination = URL(fileURLWithPath: args[2])
let transparent = args[3] == "transparent"
let src = CGImageSourceCreateWithURL(source as CFURL, nil)!
let image = CGImageSourceCreateImageAtIndex(src, 0, nil)!
let w = image.width, h = image.height, stride = w * 4
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let flags = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
var bytes = [UInt8](repeating: 0, count: h * stride)
bytes.withUnsafeMutableBytes { buffer in
    let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: stride, space: space, bitmapInfo: flags)!
    ctx.setBlendMode(.copy)
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
}
let n = w*h
var blue = [Double](repeating:0,count:n)
for i in 0..<n { let p=i*4; let a=Double(bytes[p+3])/255; if a > 0.03 { blue[i]=min(255,Double(bytes[p+2])/a) } }
// Detect the dark outside connected to the image perimeter. Preserve any
// dark internal paper pixels enclosed by the mark, rather than stripping them.
var outside = [Bool](repeating:false,count:n), queue=[Int](); queue.reserveCapacity(n)
func add(_ i:Int) { if i>=0 && i<n && !outside[i] && blue[i]<49 { outside[i]=true; queue.append(i) } }
for x in 0..<w {add(x); add((h-1)*w+x)}
for y in 0..<h {add(y*w); add(y*w+w-1)}
var head=0
while head<queue.count {let i=queue[head]; head+=1; let x=i%w; if x>0{ add(i-1) }; if x<w-1{ add(i+1) }; add(i-w);add(i+w)}
let background:[Double] = [16,20,27], target:[Double] = [18,19,20]
func clamp(_ x:Double,_ lo:Double=0,_ hi:Double=1)->Double{min(hi,max(lo,x))}
func byte(_ x:Double)->UInt8{UInt8(clamp(x,0,255).rounded())}
var opaquePaper=0, backgroundPixels=0
for i in 0..<n {
    let p=i*4, originalAlpha=Double(bytes[p+3])/255
    if originalAlpha == 0 { continue }
    let original = (0..<3).map { clamp(Double(bytes[p+$0])/originalAlpha,0,255) }
    var a:Double
    if !outside[i] && blue[i]>=49 {
        // Full-contact interior pixels stay exactly as authored.
        let x=i%w, y=i/w
        let edge=[x>0 ? i-1:i,x<w-1 ? i+1:i,y>0 ? i-w:i,y<h-1 ? i+w:i].contains{outside[$0]}
        a = edge ? clamp((blue[i]-33)/30) : 1
    } else if !outside[i] { a=1 } else { a=clamp((blue[i]-33)/30) }
    if a >= 0.999 { opaquePaper += 1; continue }
    if a <= 0.001 { backgroundPixels+=1; a=0 }
    if transparent {
        // Subtract the original backing contribution from edge pixels to
        // avoid a blue fringe when composited on arbitrary surfaces.
        let outAlpha=originalAlpha*a
        for c in 0..<3 { bytes[p+c]=byte(clamp(original[c]-background[c]*(1-a),0,255*a)*originalAlpha) }
        bytes[p+3]=byte(outAlpha*255)
    } else {
        for c in 0..<3 {
            let result = a == 0 ? target[c] : clamp(original[c]+(target[c]-background[c])*(1-a),0,255)
            bytes[p+c]=byte(result*originalAlpha)
        }
        // Deliberately retain the original alpha (opaque iOS, rounded macOS).
    }
}
let outputFlags = source.lastPathComponent == "Icon.png" && !transparent ? (CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue) : flags
let png = bytes.withUnsafeMutableBytes { buffer -> CGImage in
    let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: stride, space: space, bitmapInfo: outputFlags)!
    return ctx.makeImage()!
}
let dest = CGImageDestinationCreateWithURL(destination as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, png, nil)
precondition(CGImageDestinationFinalize(dest))
print("\(source.lastPathComponent) \(w)x\(h): solid-paper \(opaquePaper), backing \(backgroundPixels), mode \(args[3])")
