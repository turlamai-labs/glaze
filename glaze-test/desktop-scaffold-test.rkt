#lang racket/base
(require rackunit
         racket/file
         racket/runtime-path)
(define-runtime-path init "../glaze-cli/private/init.rkt")
(define init-project (dynamic-require init 'init-project))
(define dir (make-temporary-file "glaze-desktop-~a" 'directory))
(dynamic-wind
 void
 (lambda ()
   (parameterize ([current-directory dir])
     (init-project "sample")
     (define html (file->string "sample/public/index.html"))
     (define css (file->string "sample/public/desktop.css"))
     ;; The scaffolded app and its acceptance script ship the
     ;; same default Content-Security-Policy (glaze#172).
     (define main-src (file->string "sample/main.rkt"))
     (define verify-src (file->string "sample/verify.rkt"))
     (define csp-rx #rx"default-src 'self'; object-src 'none'; base-uri 'none'")
     (check-true (regexp-match? #rx"desktop[.]css" html))
     (check-true (regexp-match? #rx"<main class=\"workspace\" tabindex=\"0\"" html))
     (check-true (regexp-match? #rx"grid-template-rows: auto minmax[(]0, 1fr[)] auto" css))
     (check-true (regexp-match? #rx"[.]workspace [{][^}]*overflow: auto" css))
     (check-true (regexp-match? #rx"prefers-color-scheme: dark" css))
     (check-true (regexp-match? #rx"forced-colors: active" css))
     (check-true (regexp-match? csp-rx main-src) "main.rkt scaffolds the default CSP")
     (check-true (regexp-match? #rx"#:content-security-policy" main-src)
                 "main.rkt passes the CSP to run-app")
     (check-true (regexp-match? csp-rx verify-src) "verify.rkt scaffolds the default CSP")
     (check-true (regexp-match? #rx"#:content-security-policy" verify-src)
                 "verify.rkt passes the CSP to run-app")
     ;; The scaffolded page must be compatible with that policy:
     ;; no inline scripts, no remote sources.
     (check-false (regexp-match? #rx"<script" html) "generated page has no inline scripts")))
 (lambda () (delete-directory/files dir)))
