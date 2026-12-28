#lang racket/base

;; Windows app icon embedding: `raco exe --ico` keeps only a fixed set of
;; sizes (16/32/48/64/128/256) and drops the intermediate ones that Windows
;; asks for at 125%/150%/175% display scaling (20/24/28 px), so the shell
;; upscales the 16 px image and the title-bar icon smears. embed-windows-icon!
;; rewrites the executable's icon group with every image the .ico carries.

(require rackunit
         racket/class
         racket/file
         racket/draw
         "../glaze/private/windows-icon.rkt")

(define windows? (eq? (system-type 'os) 'windows))

(define (png-bytes size)
  (define bm (make-bitmap size size))
  (define dc (new bitmap-dc% [bitmap bm]))
  (send dc set-brush (make-object color% 20 80 200) 'solid)
  (send dc draw-rectangle 0 0 size size)
  (define out (open-output-bytes))
  (send bm save-file out 'png)
  (get-output-bytes out))

;; A minimal ICONDIR with the given sizes, PNG payloads.
(define (ico-bytes sizes)
  (define (u16 v)
    (bytes (bitwise-and v 255) (arithmetic-shift v -8)))
  (define (u32 v)
    (bytes-append (u16 (bitwise-and v #xffff)) (u16 (arithmetic-shift v -16))))
  (define images (map png-bytes sizes))
  (define header (bytes-append (u16 0) (u16 1) (u16 (length images))))
  (define entries
    (let loop ([images images]
               [sizes sizes]
               [offset (+ 6 (* 16 (length images)))])
      (if (null? images)
          '()
          (let ([image (car images)]
                [size (car sizes)])
            (cons (bytes-append (bytes size size 0 0)
                                (u16 1)
                                (u16 32)
                                (u32 (bytes-length image))
                                (u32 offset))
                  (loop (cdr images) (cdr sizes) (+ offset (bytes-length image))))))))
  (apply bytes-append header (append entries images)))

(when windows?
  (define tmp (make-temporary-file "glaze-icon-~a" #f (find-system-path 'temp-dir)))
  (define exe (path-replace-extension tmp ".exe"))
  (define ico (path-replace-extension tmp ".ico"))
  (copy-file (build-path (find-system-path 'sys-dir) "where.exe") exe #t)
  (display-to-file (ico-bytes '(16 20 32)) ico #:exists 'replace)
  (check-false (exe-icon-group exe) "a stock system exe carries no APPLICATION group")
  (embed-windows-icon! exe ico)
  (check-equal? (exe-icon-group exe) '([16 16 1] [20 20 2] [32 32 3]))
  ;; Idempotent: a second embed replaces the group instead of stacking one.
  (embed-windows-icon! exe ico)
  (check-equal? (exe-icon-group exe) '([16 16 1] [20 20 2] [32 32 3]))
  (delete-directory/files tmp)
  (delete-file exe)
  (delete-file ico))
