"""Checks compat/NSExpression.swift against Apple's own on this Mac."""
import platform
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
COMPARE = """
import Foundation

@main struct Compare {
    static func main() {
        func number() -> String {
            switch Int.random(in: 0..<4) {
            case 0: return String(Int.random(in: 0...9))
            case 1: return String(Int.random(in: 0...9_999_999_999))
            case 2: return "." + String(Int.random(in: 0...999))
            default: return "\\(Int.random(in: 0...9999)).\\(Int.random(in: 0...999))"
            }
        }
        var expressions = ["7/2", "-7/2", "5/0", "0/0", "5.0/0", "6--2", "2*-3", "007+1", "9999999999*9999999999"]
        for _ in 0..<20_000 {
            var text = Bool.random() ? "-" : ""
            text += number()
            for _ in 0..<Int.random(in: 0...3) { text += ["+", "-", "*", "/", "*-", "+-"].randomElement()! + number() }
            expressions.append(text)
        }
        var wrong = 0
        for text in expressions {
            let apple = Foundation.NSExpression(format: text).expressionValue(with: nil, context: nil) as? Double
            let ours = NSExpression(format: text).expressionValue(with: nil, context: nil) as? Double
            let same = apple == ours || (apple?.isNaN == true && ours?.isNaN == true)
            if !same { wrong += 1; if wrong <= 10 { print(text, "apple:", apple as Any, "ours:", ours as Any) } }
        }
        print("compared \\(expressions.count), wrong \\(wrong)")
        exit(wrong == 0 ? 0 : 1)
    }
}
"""


@unittest.skipUnless(platform.system() == "Darwin", "needs Apple's Foundation")
class NSExpressionTests(unittest.TestCase):
    def test_gives_the_same_answers_as_apple(self):
        with tempfile.TemporaryDirectory() as folder:
            main, program = Path(folder) / "Compare.swift", Path(folder) / "compare"
            main.write_text(COMPARE)
            subprocess.run(["xcrun", "--sdk", "macosx", "swiftc", "-O", str(main), str(ROOT / "compat/NSExpression.swift"),
                            "-o", str(program)], check=True, capture_output=True, text=True)
            result = subprocess.run([str(program)], capture_output=True, text=True, timeout=50)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr[-500:])


if __name__ == "__main__":
    unittest.main()
