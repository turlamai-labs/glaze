#lang racket/base

;; Windows app icon embedding. `raco exe --ico` keeps only a fixed set of
;; sizes (16/32/48/64/128/256) and drops the intermediate ones that Windows
;; actually asks for at 125%/150%/175% display scaling (20/24/28 px); the
;; shell then upscales the 16 px image and the title-bar icon degrades to a
;; smear. This owner rewrites the executable's icon group with every image
;; the .ico file carries, so the loader never has to scale a small image.

(require ffi/unsafe
         racket/file)

(provide embed-windows-icon!
         exe-icon-group)

(define RT_ICON 3)
(define RT_GROUP_ICON 14)
(define group-name "APPLICATION") ; the group name `raco exe --ico` writes
(define LANG-US #x0409)

(define (kernel32)
  (if (eq? (system-type 'os) 'windows)
      (ffi-lib "kernel32")
      (error 'embed-windows-icon! "Windows only")))

(define (win-fun name type)
  (get-ffi-obj name (kernel32) type))

;; --- resource enumeration ---------------------------------------------------

;; All language ids of one named resource (for deleting stale copies).
(define (resource-langs hmodule type name-ptr)
  (define langs-box (box '()))
  (define EnumLangs
    (win-fun "EnumResourceLanguagesW"
             (_fun _pointer
                   _intptr
                   _pointer
                   (_fun _pointer _intptr _pointer _uint16 _pointer -> _bool)
                   _pointer
                   ->
                   _bool)))
  (EnumLangs hmodule
             type
             name-ptr
             (λ (h t n lang l)
               (set-box! langs-box (cons lang (unbox langs-box)))
               #t)
             #f)
  (unbox langs-box))

;; All integer ids of a resource type (RT_ICON ids).
(define (resource-ids hmodule type)
  (define ids-box (box '()))
  (define EnumNames
    (win-fun
     "EnumResourceNamesW"
     (_fun _pointer _intptr (_fun _pointer _intptr _intptr _pointer -> _bool) _pointer -> _bool)))
  (EnumNames hmodule
             type
             (λ (h t n l)
               (set-box! ids-box (cons n (unbox ids-box)))
               #t)
             #f)
  (unbox ids-box))

;; The APPLICATION group an executable carries, as a list of
;; (width height rt-icon-id) in group order; #f when there is none.
(define (exe-icon-group exe-path)
  (define group-box (box #f))
  (define EnumNames
    (win-fun
     "EnumResourceNamesW"
     (_fun _pointer _intptr (_fun _pointer _intptr _intptr _pointer -> _bool) _pointer -> _bool)))
  (define FindResourceExW
    (win-fun "FindResourceExW" (_fun _pointer _intptr _intptr _uint16 -> _pointer)))
  (define LoadResource (win-fun "LoadResource" (_fun _pointer _pointer -> _pointer)))
  (define SizeofResource (win-fun "SizeofResource" (_fun _pointer _pointer -> _uint32)))
  (define LockResource (win-fun "LockResource" (_fun _pointer -> _pointer)))
  (define hmod (load-as-datafile exe-path))
  (EnumNames hmod
             RT_GROUP_ICON
             (λ (h t name l)
               (define res (FindResourceExW hmod RT_GROUP_ICON name LANG-US))
               (when res
                 (define g (LoadResource hmod res))
                 (define p (LockResource g))
                 (define n (SizeofResource hmod res))
                 (define b (make-bytes n))
                 (memcpy b p n)
                 (define (u16 i)
                   (+ (bytes-ref b i) (arithmetic-shift (bytes-ref b (add1 i)) 8)))
                 (define count (u16 4))
                 (set-box! group-box
                           (for/list ([i (in-range count)])
                             (define e (+ 6 (* 14 i)))
                             (list (bytes-ref b e) (bytes-ref b (add1 e)) (u16 (+ e 12))))))
               #t)
             #f)
  (unbox group-box))

;; --- .ico parsing -----------------------------------------------------------

;; ICONDIR -> list of (size bytes), in file order.
(define (ico-images b)
  (define (u16 i)
    (+ (bytes-ref b i) (arithmetic-shift (bytes-ref b (add1 i)) 8)))
  (define (u32 i)
    (+ (u16 i) (arithmetic-shift (u16 (+ i 2)) 16)))
  (define count (u16 4))
  (unless (= (u16 2) 1)
    (error 'embed-windows-icon! "not an icon file"))
  (for/list ([n (in-range count)])
    (define e (+ 6 (* 16 n)))
    (define w (bytes-ref b e))
    (define size (u32 (+ e 8)))
    (define offset (u32 (+ e 12)))
    (cons (if (zero? w) 256 w) (subbytes b offset (+ offset size)))))

(define (u16 v)
  (bytes (bitwise-and v 255) (arithmetic-shift v -8)))
(define (u32 v)
  (bytes-append (u16 (bitwise-and v #xffff)) (u16 (arithmetic-shift v -16))))

;; GRPICONDIR + one GRPICONDIRENTRY per image, pointing at RT_ICON ids 1..n.
(define (group-bytes images)
  (define header (bytes-append (u16 0) (u16 1) (u16 (length images))))
  (define entries
    (for/list ([(img i) (in-indexed images)])
      (define size (car img))
      (define data (cdr img))
      (define dim (if (>= size 256) 0 size))
      (bytes-append (bytes dim dim 0 0) (u16 1) (u16 32) (u32 (bytes-length data)) (u16 (add1 i)))))
  (apply bytes-append header entries))

;; --- writing ----------------------------------------------------------------

(define (->cptr b)
  (define c (malloc (bytes-length b) 'atomic))
  (memcpy c b (bytes-length b))
  c)

;; UTF-16LE, NUL-terminated (ASCII names only: the group name is ours).
(define (wide-ptr s)
  (->cptr (apply bytes-append
                 (append (for/list ([c (in-string s)])
                           (bytes (char->integer c) 0))
                         (list (bytes 0 0))))))

(define (load-as-datafile path)
  (define LoadLibraryExW
    (win-fun "LoadLibraryExW" (_fun _string/utf-16 _pointer _uint32 -> _pointer)))
  (define h (LoadLibraryExW (path->string path) #f 2)) ; LOAD_LIBRARY_AS_DATAFILE
  (when (not h)
    (error 'embed-windows-icon! "cannot load ~a" path))
  h)

(define (embed-windows-icon! exe-path ico-path)
  (define BeginUpdateResourceW
    (win-fun "BeginUpdateResourceW" (_fun _string/utf-16 _bool -> _pointer)))
  (define UpdateResourceW
    (win-fun "UpdateResourceW" (_fun _pointer _intptr _intptr _uint16 _pointer _uint32 -> _bool)))
  (define EndUpdateResourceW (win-fun "EndUpdateResourceW" (_fun _pointer _bool -> _bool)))
  (define FreeLibrary (win-fun "FreeLibrary" (_fun _pointer -> _bool)))
  (define images (ico-images (file->bytes ico-path)))
  (define group (group-bytes images))
  ;; Delete what `raco exe --ico` wrote (any language, any leftover id),
  ;; then write the complete set at one language.
  (define hmod (load-as-datafile exe-path))
  (define group-ptr (wide-ptr group-name))
  (define stale-langs (resource-langs hmod RT_GROUP_ICON group-ptr))
  (define stale-ids (resource-ids hmod RT_ICON))
  (FreeLibrary hmod)
  (define h (BeginUpdateResourceW (path->string exe-path) #f))
  (unless h
    (error 'embed-windows-icon! "BeginUpdateResource failed for ~a" exe-path))
  (define ok
    (for/and ([lang (in-list stale-langs)])
      (UpdateResourceW h RT_GROUP_ICON (cast group-ptr _pointer _intptr) lang #f 0)))
  (define ok-icons
    (for/and ([id (in-list stale-ids)])
      (UpdateResourceW h RT_ICON id LANG-US #f 0)))
  (define written
    (for/and ([(img i) (in-indexed images)])
      (define data (cdr img))
      (UpdateResourceW h RT_ICON (add1 i) LANG-US (->cptr data) (bytes-length data))))
  (define written-group
    (UpdateResourceW h
                     RT_GROUP_ICON
                     (cast group-ptr _pointer _intptr)
                     LANG-US
                     (->cptr group)
                     (bytes-length group)))
  (define ok* (and ok ok-icons written written-group))
  (define done (EndUpdateResourceW h (not ok*)))
  (unless (and ok* done)
    (error 'embed-windows-icon! "writing the icon group into ~a failed" exe-path))
  (void))
