#lang racket/base

;; Version and channel policy come from glaze/semver (Keel owns SemVer
;; precedence, Glaze owns channel policy); this module only carries the
;; managed-update names so the two update modules can be required together.
(require (only-in "../semver.rkt"
                  semver?
                  semver-compare
                  semver<?
                  semver<=?
                  semver=?
                  semver>=?
                  semver>?
                  valid-update-channel?
                  channel-accepts-version?))

(provide version?
         version-compare
         version<?
         version<=?
         version=?
         version>=?
         version>?
         valid-channel?
         channel-accepts-version?)

(define version? semver?)
(define version-compare semver-compare)
(define version<? semver<?)
(define version<=? semver<=?)
(define version=? semver=?)
(define version>=? semver>=?)
(define version>? semver>?)
(define valid-channel? valid-update-channel?)
