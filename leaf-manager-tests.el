;;; leaf-manager-tests.el --- Test definitions for leaf-manager  -*- lexical-binding: t; -*-

;; Copyright (C) 2019  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; URL: https://github.com/conao3/leaf-manager.el

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <http://www.gnu.org/licenses/>.

;;; Commentary:

;; Test definitions for `leaf-manager'.


;;; Code:

(require 'cort)
(require 'leaf-manager)

(defmacro cort-deftest-with-equal (name form)
  "Return `cort-deftest' compare by `equal' for NAME, FORM.

Example:
  (p (cort-deftest-with-equal leaf/disabled
       '((asdf asdf-fn)
         (uiop uiop-fn))))
   => (cort-deftest leaf/disabled
        '((:equal 'asdf asdf-fn)
          (:equal 'uiop uiop-fn)))"
  (declare (indent 1))
  `(cort-deftest ,name
     ',(mapcar (lambda (elm)
                 `(:equal ,(cadr elm) ,(car elm)))
               (cadr form))))


;;; test definitions

(cort-deftest leaf-manager/read-contents
  '((:equal
     (let ((leaf-manager-file (make-temp-file "leaf-manager"))
           (leaf-manager--contents nil))
       (unwind-protect
           (progn
             (with-temp-file leaf-manager-file
               (insert "nil\n(setq example t)\n; trailing comment"))
             (alist-get 'body (gethash 'emacs (leaf-manager--contents))))
         (delete-file leaf-manager-file)))
     '(nil (setq example t)))))

(cort-deftest leaf-manager/reject-incomplete-edit
  '((:eq
     (let ((leaf-manager--contents (make-hash-table :test 'eq))
           (leaf-manager-buffer nil)
           (write-called nil))
       (with-temp-buffer
         (leaf-manager-edit-mode)
         (setq leaf-manager-buffer (current-buffer)
               leaf-manager--edit-contents leaf-manager--contents)
         (insert "(leaf leaf-manager\n(")
         (cl-letf (((symbol-function 'leaf-manager-write-contents)
                    (lambda () (setq write-called t) nil)))
           (condition-case nil
               (leaf-manager-edit-commit)
             (user-error
              (and (not write-called)
                   (hash-table-p leaf-manager--contents)))))))
     t)))

(defmacro leaf-manager-test--with-init (text &rest body)
  "Run BODY with a temporary init file containing TEXT."
  (declare (indent 1))
  `(let ((leaf-manager-file (make-temp-file "leaf-manager"))
         (leaf-manager--contents nil)
         (leaf-manager-buffer nil))
     (unwind-protect
         (progn
           (with-temp-file leaf-manager-file (insert ,text))
           ,@body)
       (when (buffer-live-p leaf-manager-buffer)
         (kill-buffer leaf-manager-buffer))
       (delete-file leaf-manager-file))))

(cort-deftest leaf-manager/round-trip-empty-config
  '((:equal
     (leaf-manager-test--with-init
         "(provide 'additional-feature)\n(leaf leaf-manager :config nil)\n(leaf *leaf-manager-footer :config (message \"footer\"))\n"
       (leaf-manager-load-contents)
       (leaf-manager-write-contents t)
       (leaf-manager-load-contents)
       (list (alist-get 'body (gethash 'emacs leaf-manager--contents))
             (alist-get 'body (gethash '*leaf-manager-footer leaf-manager--contents))
             (alist-get 'body (gethash 'leaf-manager leaf-manager--contents))))
     '(((provide 'additional-feature)) (:config (message "footer")) nil))))

(cort-deftest leaf-manager/edit-save-and-discard
  '((:equal
     (leaf-manager-test--with-init
         "(leaf leaf-manager :config (leaf example :config (setq fill-column 72)) (leaf other))\n"
       (save-window-excursion
         (leaf-manager-load-contents)
         (leaf-manager '(example))
         (with-current-buffer leaf-manager-buffer
           (let ((initial-point (point)))
             (erase-buffer)
             (insert "(leaf leaf-manager :config (leaf example :config (setq fill-column 96)))")
             (cl-letf (((symbol-function 'yes-or-no-p) (lambda (_) nil)))
               (leaf-manager-edit-commit))
             (let ((before (alist-get 'body (gethash 'example leaf-manager--contents))))
               (cl-letf (((symbol-function 'yes-or-no-p) (lambda (_) t)))
                 (leaf-manager-edit-commit))
               (leaf-manager-load-contents)
               (list initial-point before
                     (alist-get 'body (gethash 'example leaf-manager--contents))
                     (and (gethash 'other leaf-manager--contents) t)
                     (buffer-live-p leaf-manager-buffer)))))))
     '(1 (:config (setq fill-column 72)) (:config (setq fill-column 96)) t nil))))

(cort-deftest leaf-manager/reject-stale-edit
  '((:equal
     (leaf-manager-test--with-init "(leaf leaf-manager)"
       (save-window-excursion
         (leaf-manager nil)
         (with-current-buffer leaf-manager-buffer
           (with-temp-file leaf-manager-file (insert "(message \"External change\")"))
           (set-file-times leaf-manager-file (time-subtract (current-time) 10))
           (list (cl-letf (((symbol-function 'yes-or-no-p) (lambda (_) t)))
                   (condition-case err
                       (leaf-manager-edit-commit)
                     (user-error (cadr err))))
                 (alist-get 'body (gethash 'emacs (leaf-manager--read-contents)))
                 (buffer-live-p leaf-manager-buffer)))))
     (list "Init file changed on disk; reopen the edit buffer to reload it"
           '((message "External change"))
           t))))


;; (provide 'leaf-manager-test)

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; leaf-manager-tests.el ends here
