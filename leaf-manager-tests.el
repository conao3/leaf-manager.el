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
(require 'ert)
(require 'leaf-manager)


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

(ert-deftest leaf-manager/reject-stale-edit-with-same-time ()
  (leaf-manager-test--with-init "(setq a 1)"
    (save-window-excursion
      (leaf-manager nil)
      (with-current-buffer leaf-manager-buffer
        (goto-char (point-max))
        (insert "\n;; Unsaved edit")
        (let ((edit (buffer-string))
              (file leaf-manager-file))
          (with-temp-file file (insert "(setq a 2)"))
          (set-file-times file leaf-manager--edit-file-time)
          (should (equal (leaf-manager--file-time file) leaf-manager--edit-file-time))
          (cl-letf (((symbol-function 'yes-or-no-p) (lambda (_) t)))
            (should-error (leaf-manager-edit-commit) :type 'user-error))
          (should (eq leaf-manager-buffer (current-buffer)))
          (should (equal edit (buffer-string)))
          (with-temp-buffer
            (insert-file-contents file)
            (should (equal "(setq a 2)" (buffer-string)))))))))

;; Bind the link name as the managed file while editing its target externally.
(cort-deftest leaf-manager/reject-stale-symlinked-edit
  '((:equal
     (leaf-manager-test--with-init "(leaf leaf-manager)"
       (let* ((target leaf-manager-file)
              (leaf-manager-file (concat target "-link")))
         (make-symbolic-link target leaf-manager-file)
         (unwind-protect
             (save-window-excursion
               (leaf-manager nil)
               (with-current-buffer leaf-manager-buffer
                 (with-temp-file target (insert "(message \"External change\")"))
                 (set-file-times target (time-subtract (current-time) 10))
                 (list (cl-letf (((symbol-function 'yes-or-no-p) (lambda (_) t)))
                         (condition-case err
                             (leaf-manager-edit-commit)
                           (user-error (cadr err))))
                       (alist-get 'body (gethash 'emacs (leaf-manager--read-contents)))
                       (buffer-live-p leaf-manager-buffer))))
           (delete-file leaf-manager-file))))
     (list "Init file changed on disk; reopen the edit buffer to reload it"
           '((message "External change"))
           t))))

(cort-deftest leaf-manager/interactive-call-prompts
  '((:equal
     (leaf-manager-test--with-init
         "(leaf leaf-manager :config (leaf example :tag \"managed\") (leaf other))"
       (save-window-excursion
         (let ((package--initialized t)
               (package-archive-contents '((cached)))
               (answers '("example" "nil")))
           (cl-letf (((symbol-function 'completing-read)
                      (lambda (&rest _) (pop answers))))
             (call-interactively #'leaf-manager))
           (with-current-buffer leaf-manager-buffer
             (goto-char (point-min))
             (list answers (read (current-buffer)))))))
     '(nil (leaf leaf-manager :config (leaf example :tag "managed"))))))

(cort-deftest leaf-manager/recursive-edit-entry
  '((:equal
     (leaf-manager-test--with-init "(leaf leaf-manager)"
       (save-window-excursion
         (let ((leaf-manager-recursive-edit t)
               (entries 0))
           (cl-letf (((symbol-function 'yes-or-no-p) (lambda (_) t))
                     ((symbol-function 'recursive-edit)
                      (lambda ()
                        (setq entries (1+ entries))
                        (when (> entries 2) (error "Unexpected nested edit"))
                        ;; Reopening inside an active recursive edit reuses it.
                        (leaf-manager nil)
                        (signal 'quit nil))))
             ;; Aborting leaves the edit buffer alive, so the next call re-enters.
             (dotimes (_ 2)
               (condition-case nil (leaf-manager nil) (quit nil)))
             (list entries (buffer-live-p leaf-manager-buffer))))))
     '(2 t))))

(defun leaf-manager-test--file-text ()
  "Return the text of the current test init file."
  (with-temp-buffer
    (insert-file-contents leaf-manager-file)
    (buffer-string)))

(ert-deftest leaf-manager/close-after-recursive-edit ()
  (dolist (command '(leaf-manager-edit-commit leaf-manager-edit-discard))
    (leaf-manager-test--with-init "(leaf leaf-manager)"
      (let ((leaf-manager-recursive-edit t))
        (cl-letf (((symbol-function 'recursive-edit) (lambda () (signal 'quit nil)))
                  ((symbol-function 'yes-or-no-p) (lambda (_) t)))
          (condition-case nil (leaf-manager nil) (quit nil))
          (let ((edit leaf-manager-buffer))
            (should (buffer-live-p edit))
            (with-current-buffer edit (funcall command))
            (should-not (buffer-live-p edit))))))))

(ert-deftest leaf-manager/close-during-recursive-edit ()
  (dolist (command '(leaf-manager-edit-commit leaf-manager-edit-discard))
    (dolist (depth '(1 2 3))
      (leaf-manager-test--with-init "(leaf leaf-manager)"
        (let ((leaf-manager-recursive-edit t)
              (current-depth 1)
              (exits 0))
          (cl-letf (((symbol-function 'recursion-depth) (lambda () current-depth))
                    ((symbol-function 'yes-or-no-p) (lambda (_) t))
                    ((symbol-function 'exit-recursive-edit)
                     (lambda () (setq exits (1+ exits))))
                    ((symbol-function 'recursive-edit)
                     (lambda ()
                       (unless (= depth 1)
                         (setq current-depth depth)
                         (funcall command)))))
            (leaf-manager nil)
            (when (= depth 1)
              (with-current-buffer leaf-manager-buffer (funcall command)))
            (should-not leaf-manager-buffer)
            (should (= exits (if (= depth 2) 1 0)))))))))

(cort-deftest leaf-manager/round-trip-golden
  '((:equal
     (leaf-manager-test--with-init
         (concat ";; A source comment.\n"
                 "(setq example t)\n"
                 "(prog1 'emacs nil (message \"startup\"))\n"
                 "(provide 'extra)\n"
                 "(leaf leaf-manager :disabled nil :config\n"
                 "  (leaf zeta :config (setq fill-column 90))\n"
                 "  (leaf alpha))\n"
                 "(leaf *leaf-manager-footer)\n"
                 "(provide 'init)\n")
       (let ((leaf-manager-template "%l\n\n%L\n\n%F\n\n(provide '%f)\n")
             (leaf-manager-template-feature-name "init"))
         (leaf-manager-load-contents)
         (leaf-manager-write-contents t)
         (let ((first (leaf-manager-test--file-text)))
           (leaf-manager-load-contents)
           (leaf-manager-write-contents t)
           (list first (equal first (leaf-manager-test--file-text))))))
     (list (concat "(prog1 'emacs\n"
                   "  (setq example t)\n"
                   "  nil\n"
                   "  (message \"startup\")\n"
                   "  (provide 'extra))\n\n"
                   "(leaf leaf-manager\n"
                   "  :disabled nil\n"
                   "  :config\n"
                   "  (leaf alpha)\n\n"
                   "  (leaf zeta\n"
                   "    :config\n"
                   "    (setq fill-column 90)))\n\n"
                   "(leaf *leaf-manager-footer)\n\n"
                   "(provide 'init)\n")
           t))))

(cort-deftest leaf-manager/empty-init
  '((:equal
     (mapcar (lambda (input)
               (leaf-manager-test--with-init input
                 (let ((leaf-manager-template "%l\n%L\n%F\n"))
                   (when (leaf-manager-validate)
                     (leaf-manager-load-contents)
                     (leaf-manager-write-contents t)
                     (leaf-manager-test--file-text)))))
             '("" "\n  ; only a comment" "(leaf leaf-manager :config nil)"))
     (make-list 3 "(prog1 'emacs)\n(leaf leaf-manager)\n\n"))))

(cort-deftest leaf-manager/validate-file-no-evaluation
  '((:equal
     (leaf-manager-test--with-init "(error \"This form must not be evaluated\")"
       (let ((original-cache leaf-manager--contents))
         (list (leaf-manager-validate)
               (eq original-cache leaf-manager--contents)
               (leaf-manager-test--file-text))))
     '(t t "(error \"This form must not be evaluated\")"))))

(cort-deftest leaf-manager/reject-malformed-init
  '((:equal
     (mapcar
      (lambda (suffix)
        (let ((input (concat "(setq first t)\n\n  " suffix)))
          (leaf-manager-test--with-init input
            (let* ((sentinel (make-hash-table :test 'eq))
                   (leaf-manager--contents sentinel)
                   (read-error
                    (condition-case err
                        (leaf-manager-load-contents)
                      (user-error (cadr err))))
                   (write-error
                    (condition-case err
                        (leaf-manager-write-contents t)
                      (user-error (cadr err)))))
              (list (and (string-match-p "line 3, column 3" read-error) t)
                    (equal read-error write-error)
                    (eq sentinel leaf-manager--contents)
                    (equal input (leaf-manager-test--file-text)))))))
      '("(" ")" "\"unterminated" "#<unreadable"))
     (make-list 4 '(t t t t)))))

(cort-deftest leaf-manager/reject-ambiguous-managed-forms
  '((:equal
     (mapcar
      (lambda (input)
        (leaf-manager-test--with-init input
          (condition-case err
              (leaf-manager-validate)
            (user-error (and (string-match-p "Invalid init form at line" (cadr err)) t)))))
      '("(leaf leaf-manager) (leaf leaf-manager)"
        "(leaf leaf-manager (message \"stray\"))"
        "(leaf leaf-manager :config (leaf emacs))"
        "(leaf leaf-manager :config (leaf *leaf-manager-footer))"
        "(leaf leaf-manager :config (leaf leaf-manager))"
        "(leaf leaf-manager :config (leaf foo) (leaf foo))"
        "(leaf leaf-manager :config (leaf foo . t))"
        "(leaf leaf-manager :config (message \"not a leaf block\"))"
        "(leaf *leaf-manager-footer) (leaf *leaf-manager-footer)"))
     (make-list 9 t))))

(cort-deftest leaf-manager/refuse-lossy-template
  '((:equal
     (let ((input "(setq before t)\n(leaf leaf-manager :config (leaf keep-me))\n"))
       (leaf-manager-test--with-init input
         (leaf-manager-load-contents)
         (let ((leaf-manager-template "%L\n"))
           (list (condition-case err
                     (leaf-manager-write-contents t)
                   (user-error (cadr err)))
                 (equal input (leaf-manager-test--file-text))))))
     '("Generated init file changed or omitted forms for emacs" t))))

(cort-deftest leaf-manager/validate-edit-no-write
  '((:equal
     (let ((input "(leaf leaf-manager :config (leaf example))"))
       (leaf-manager-test--with-init input
         (save-window-excursion
           (leaf-manager '(example))
           (with-current-buffer leaf-manager-buffer
             (let ((valid (leaf-manager-validate)))
               (erase-buffer)
               (insert ";; nothing here\n")
               (let ((empty-message
                      (condition-case err
                          (leaf-manager-validate)
                        (user-error (cadr err)))))
                 (erase-buffer)
                 (insert "(leaf leaf-manager)\n  (")
                 (list valid
                       empty-message
                       (condition-case err
                           (leaf-manager-edit-commit)
                         (user-error (cadr err)))
                       (equal input (leaf-manager-test--file-text))
                       (buffer-live-p leaf-manager-buffer))))))))
     '(t "The edit buffer is empty; expected a leaf-manager block"
         "Unexpected text after the leaf-manager block at line 2" t t))))

(cort-deftest leaf-manager/template-compatibility
  '((:equal
     (let ((contents (make-hash-table :test 'eq)))
       (cl-letf (((symbol-function 'leaf-convert-insert-template)
                  (lambda (_) (signal 'void-function '(package--prepare-dependencies)))))
         (leaf-manager--package-form 'example contents)))
     '(leaf example))
    (:equal
     (let ((contents (make-hash-table :test 'eq)))
       (cl-letf (((symbol-function 'leaf-convert-insert-template)
                  (lambda (_) (signal 'void-function '(another-function)))))
         (condition-case err
             (leaf-manager--package-form 'example contents)
           (void-function (cadr err)))))
     'another-function)))

(cort-deftest leaf-manager/complete-without-refreshing
  '((:equal
     (leaf-manager-test--with-init "(leaf leaf-manager :config (leaf existing))"
       (let ((package--initialized t)
             (package-archive-contents nil)
             (package-alist '((installed)))
             (answers '("existing" "")))
         (cl-letf (((symbol-function 'package-read-all-archive-contents)
                    (lambda () (setq package-archive-contents '((cached)))))
                   ((symbol-function 'package-refresh-contents)
                    (lambda () (error "Unexpected network refresh")))
                   ((symbol-function 'locate-file-completion-table)
                    (lambda (&rest _) '("local" "directory/")))
                   ((symbol-function 'completing-read)
                    (lambda (_prompt candidates)
                      (unless (and (member "existing" candidates)
                                   (member "installed" candidates)
                                   (member "cached" candidates)
                                   (member "local" candidates)
                                   (not (member "emacs" candidates))
                                   (not (member "directory/" candidates)))
                        (error "Unexpected candidates: %S" candidates))
                      (pop answers))))
           (leaf-manager--read-packages (leaf-manager--read-contents)))))
     '(existing))))


;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; leaf-manager-tests.el ends here
