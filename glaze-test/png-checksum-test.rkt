#lang racket/base
(require rackunit
         glaze/private/png)
;; Use an independent bit-at-a-time reference for every chunk, including IDAT.
(define (reference bs)
  (bitwise-xor #xffffffff
               (for/fold ([v #xffffffff]) ([b (in-bytes bs)])
                 (for/fold ([c (bitwise-xor v b)]) ([_ (in-range 8)])
                   (bitwise-xor (arithmetic-shift c -1) (if (odd? c) #xedb88320 0))))))
(check-equal? (reference #"123456789") #xcbf43926)
(for ([channels '(3 4)])
  (define png
    (rgb-png-bytes 256
                   100
                   (make-bytes (* 256 100 channels) 111)
                   #:channels channels
                   #:stride (* 256 channels)))
  (let loop ([start 8])
    (when (< start (bytes-length png))
      (define end (+ start 8 (integer-bytes->integer png #f #t start (+ 4 start))))
      (check-equal? (integer-bytes->integer png #f #t end (+ 4 end))
                    (reference (subbytes png (+ start 4) end)))
      (loop (+ end 4)))))
