#lang racket/base

;; Schema-1 signed feed and bounded update lifecycle on top of glaze/update,
;; which owns the shared structs, verification and synchronous API. The
;; managed pipeline's steps are internal to this module's lifecycle and are
;; not re-exported under the synchronous API's names.
(require "managed-update/crypto.rkt"
         "managed-update/identity.rkt"
         "managed-update/manifest.rkt"
         "managed-update/platform-adapter.rkt"
         "managed-update/updater.rkt"
         "managed-update/version.rkt"
         "managed-update/managed-updater.rkt")

(provide (except-out (all-from-out "managed-update/crypto.rkt"
                                   "managed-update/identity.rkt"
                                   "managed-update/manifest.rkt"
                                   "managed-update/platform-adapter.rkt"
                                   "managed-update/updater.rkt"
                                   "managed-update/version.rkt"
                                   "managed-update/managed-updater.rkt")
                     select-update
                     download-update
                     fetch-update-manifest
                     make-install-plan
                     execute-install-plan!))
