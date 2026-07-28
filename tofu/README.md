## Summary Checklist for Future Code

- **Functions (`yamlencode`, `jsonencode`, `md5`)** $\rightarrow$ All inputs must be known at plan time, or the entire output becomes `(known after apply)`.
    
- **String Templates (`<<-EOF`, `"hello ${var}"`)** $\rightarrow$ Static text segments remain known at plan time, allowing string-length assertions to succeed.

