# POSIX awk URL decoder for GL-WOL.  No strtonum, no printf "%b" \x dependency.
# Converts "+" to space and each %XX to its byte, preserving all other bytes.
# Handles multi-byte UTF-8 (each byte decoded separately) and keeps any
# literal "%" not followed by two hex digits unchanged.
# Read one line from stdin, write the decoded result to stdout (no trailing
# newline unless the input had one).
{
    out = ""
    s   = $0
    n   = length(s)
    i   = 1
    while (i <= n) {
        c = substr(s, i, 1)
        if (c == "+") {
            out = out " "
            i++
            continue
        }
        if (c == "%" && i + 2 <= n) {
            h1 = toupper(substr(s, i + 1, 1))
            h2 = toupper(substr(s, i + 2, 1))
            v1 = index("0123456789ABCDEF", h1)
            v2 = index("0123456789ABCDEF", h2)
            if (v1 > 0 && v2 > 0) {
                out = out sprintf("%c", (v1 - 1) * 16 + (v2 - 1))
                i += 3
                continue
            }
        }
        out = out c
        i++
    }
    printf "%s", out
}