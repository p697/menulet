"""Check production UI entry points without scanning data or user content."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SWIFT = ("App/Sources", "App/Widget", "Kit/Sources/Screens", "Kit/Sources/Ink")
KOTLIN = ("android/app/src/main/java", "android/core/src/main/kotlin")
SWIFT_RULES = (
    (r"^\s*Menu\s*[{(]|\.contextMenu\b", "Use PaperMenu for actions"),
    (r"\.buttonStyle\(\.glass\w*|\.glass[Ee]ffect|\.\w+Material\b", "Use a paper surface"),
    (r"\.toolbar\s*\{", "Use inkToolbar for actions"),
)
COMMON_RULES = (
    (r"\b[Aa]rtStyle\b", "The artwork is determined by the recipe"),
)


def check():
    for folder in SWIFT + KOTLIN:
        suffix = "*.swift" if folder in SWIFT else "*.kt"
        rules = COMMON_RULES + (SWIFT_RULES if folder in SWIFT else ())
        for path in (ROOT / folder).rglob(suffix):
            source = path.read_text()
            for pattern, guidance in rules:
                for match in re.finditer(pattern, source, re.MULTILINE):
                    line = source.count("\n", 0, match.start()) + 1
                    yield f"{path.relative_to(ROOT)}:{line} {guidance}"


if __name__ == "__main__":
    issues = list(check())
    if issues:
        raise SystemExit("\n".join(issues))
    print("Menulet design checks passed")
