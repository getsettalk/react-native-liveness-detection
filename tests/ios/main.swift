import Foundation

// The iOS step rules, run on the Mac: `yarn test:ios`. Mirrors FaceStepsTest.kt.

var failures = 0
func check(_ ok: Bool, _ what: String) {
  if !ok { failures += 1 }
  print(ok ? "ok  " : "FAIL", what)
}

let ahead = FaceFrame(faces: 1, height: 0.5, eyesOpen: 0.95, smile: 0.1)
var clock: TimeInterval = 1

func with(_ change: (inout FaceFrame) -> Void) -> FaceFrame {
  var f = ahead
  change(&f)
  return f
}

/// Shows the same picture for a while; true when a photo is taken.
func show(_ flow: FaceSteps, _ face: FaceFrame, _ seconds: TimeInterval = 1.5) -> Bool {
  let end = clock + seconds
  while clock <= end {
    clock += 0.05
    if flow.onFrame(face, now: clock).take { return true }
  }
  return false
}

func hint(_ flow: FaceSteps, _ face: FaceFrame) -> FaceSteps.Hint {
  clock += 0.05
  return flow.onFrame(face, now: clock).hint
}

let closed = with { $0.eyesOpen = 0.05 }
let smiling = with { $0.smile = 0.95 }
let left = with { $0.yaw = 32 }
let right = with { $0.yaw = -32 }

let flow = FaceSteps(["front", "blink", "smile", "turn_left", "turn_right"])
for (i, face) in [ahead, closed, smiling, left, right].enumerated() {
  let step = flow.current!
  if i > 0 { check(!show(flow, ahead), "looking ahead is not \(step)") }
  check(show(flow, face), "\(step) is seen")
  flow.next()
}
check(flow.done, "all steps done")

check(!show(FaceSteps(["smile"]), smiling, 5), "a still picture of a smile doesn't pass")
check(!show(FaceSteps(["turn_left"]), left, 5), "a still picture from the side doesn't pass")
check(!show(FaceSteps(["blink"]), closed, 5), "a still picture with closed eyes doesn't pass")

let front = FaceSteps(["front"])
check(!show(front, ahead, 0.5), "front needs time")
check(hint(front, FaceFrame(faces: 0)) == .noFace, "no face")
check(!show(front, ahead, 0.5), "and starts again after a gap")
check(show(front, ahead, 0.6), "front is seen")

let wrong = FaceSteps(["front"])
check(hint(wrong, with { $0.faces = 2 }) == .oneFace, "two faces")
check(hint(wrong, with { $0.light = 20 }) == .dark, "too dark")
check(hint(wrong, with { $0.height = 0.2 }) == .closer, "too far away")
check(hint(wrong, with { $0.height = 0.9 }) == .farther, "too close")
check(hint(wrong, with { $0.centerX = 0.8 }) == .center, "not in the middle")
check(hint(wrong, with { $0.yaw = 20 }) == .lookAhead, "not looking ahead")

let turn = FaceSteps(["turn_left"], turnAngle: 40)
_ = show(turn, ahead, 0.1)
check(hint(turn, with { $0.yaw = -36 }) == .otherSide, "the other side")
check(!show(turn, left), "turnAngle is respected")
check(show(turn, with { $0.yaw = 42 }), "turned far enough")

print(failures == 0 ? "\nAll passed" : "\n\(failures) failed")
exit(failures == 0 ? 0 : 1)
