;;; capsule.el --- fixed World Circuit Gnus capsule -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'json)
(require 'gfw-native-lab)
(require 'gfw-fixture)

(set-language-environment "UTF-8")
(prefer-coding-system 'utf-8-unix)
(set-default-coding-systems 'utf-8-unix)

(defun wc-gnus-capsule--read-json (path)
  (with-temp-buffer
    (insert-file-contents path)
    (json-parse-buffer :object-type 'alist :array-type 'list
                       :null-object :unknown :false-object :json-false)))

(defun wc-gnus-capsule--visible-summary-text ()
  "Return native summary text with GFW's display-only before-strings." 
  (let ((text (buffer-substring-no-properties (point-min) (point-max)))
        (overlays (sort (copy-sequence gfw-native--overlays)
                        (lambda (a b) (> (overlay-start a) (overlay-start b))))))
    (dolist (overlay overlays)
      (let ((at (- (overlay-start overlay) (point-min)))
            (prefix (overlay-get overlay 'before-string)))
        (when (and (stringp prefix) (<= 0 at) (<= at (length text)))
          (setq text (concat (substring text 0 at)
                             (substring-no-properties prefix)
                             (substring text at))))))
    text))

(defun wc-gnus-capsule--reflow (text)
  "Normalize line wrapping from the no-display batch frame for studio use."
  (mapconcat (lambda (paragraph)
               (replace-regexp-in-string "[ \t\n]+" " " (string-trim paragraph)))
             (split-string text "\n[ \t]*\n" t) "\n\n"))

(defun wc-gnus-capsule--article-text (number)
  (unless (and (integerp number) (> number 0)
               (gnus-summary-goto-subject number t)
               (= number (gnus-summary-article-number)))
    (error "The native summary could not select a known local article"))
  (gnus-summary-select-article)
  (unless (and (gnus-buffer-live-p gnus-article-buffer)
               (with-current-buffer (get-buffer gnus-article-buffer)
                 (derived-mode-p 'gnus-article-mode)))
    (error "Gnus did not render the selected article"))
  (with-current-buffer (get-buffer gnus-article-buffer)
    (let* ((body (wc-gnus-capsule--reflow
                  (buffer-substring-no-properties (point-min) (point-max))))
           (row (gfw-native--article-match))
           (bar (and row (mapconcat #'substring-no-properties
                                    (delq nil (copy-sequence
                                               (gfw-native--article-bar row))) ""))))
      (list body (or bar "")))))

(defun wc-gnus-capsule-run ()
  "Open the fixed synthetic game fixture in real local Gnus and export text." 
  (let* ((fixture (getenv "WC_GNUS_FIXTURE"))
         (dest (getenv "WC_GNUS_RAW_OUT"))
         (threads (gfw-native-read-threads fixture))
         (generation (make-symbol "world-circuit-capsule"))
         (summary nil)
         (index nil)
         (sections nil))
    (unless (and (stringp fixture) (file-regular-p fixture)
                 (stringp dest) (not (file-remote-p fixture)) (not (file-remote-p dest)))
      (error "Capsule input and output must be local regular paths"))
    (setq gfw-fixture--default-file fixture)
    (setq summary (gfw-fixture-start fixture "Emacs" #'gfw-native-lab--settings)
          index (gfw-native-index-read fixture "Emacs" '(nnml "") "gfw.Emacs" generation))
    (with-current-buffer summary
      (setq-local gfw-native--generation generation)
      (gfw-native-connect index)
      (unless (and (derived-mode-p 'gnus-summary-mode)
                   (eq gfw-native--active index)
                   (gfw-native--scope-p)
                   (= (length gfw-native--overlays) (length gnus-newsgroup-headers)))
        (error "Workbench did not attach to the exact synthetic Gnus summary"))
      (push `((id . "summary") (label . "World Circuit mail")
              (kind . "summary")
              (text . ,(wc-gnus-capsule--visible-summary-text)))
            sections))
    (dolist (thread threads)
      (when (equal (alist-get 'group thread) "Emacs")
        (let* ((root (alist-get 'root thread))
               (root-id (gfw-native--id root))
               (row (gethash root-id (gfw-native-index-rows index)))
               (header (cl-find root-id gnus-newsgroup-headers
                                :key #'mail-header-id :test #'equal)))
          (unless (and (gfw-native-row-p row) header
                       (equal (gfw-native-row-id row) root-id)
                       (gfw-native-member-p index row))
            (error "Synthetic ID check failed root=%S root-id=%S row=%S header=%S rows=%d"
                   root root-id row header (hash-table-count (gfw-native-index-rows index))))
          (cl-loop for message in (alist-get 'messages thread)
                   for position from 0
                   for message-id = (gfw-native--id (alist-get 'id message))
                   for message-row = (gethash message-id (gfw-native-index-rows index))
                   for message-header = (cl-find message-id gnus-newsgroup-headers
                                                 :key #'mail-header-id :test #'equal)
                   for section-id = (if (zerop position)
                                        (alist-get 'id thread)
                                      (format "%s-reply-%d" (alist-get 'id thread) position))
                   do
                   (unless (and (gfw-native-row-p message-row) message-header
                                (gfw-native-member-p index message-row))
                     (error "Synthetic message identity failed native verification"))
                   (with-current-buffer summary
                     (let* ((rendered (wc-gnus-capsule--article-text
                                       (mail-header-number message-header)))
                            (article (car rendered))
                            (bar (cadr rendered)))
                       (push `((id . ,section-id)
                               (thread_id . ,(alist-get 'id thread))
                               (label . ,(alist-get 'subject message))
                               (kind . "article")
                               (message_id . ,message-id)
                               (parent_id . ,(unless (zerop position) root-id))
                               (workbench_header . ,bar)
                               (text . ,article))
                             sections)))))))
    (gfw-native-disconnect)
    (let ((payload `((schema . "world-circuit.gnus.v1")
                     (provider . "Gnus Fleet Workbench")
                     (release . "0.7.0-preview.2")
                     (runtime . ,(format "GNU Emacs %s · Gnus · batch -Q" emacs-version))
                     (source . "synthetic World Circuit game-only messages")
                     (network . :json-false)
                     (sending . :json-false)
                     (sections . ,(vconcat (nreverse sections))))))
      (let ((coding-system-for-write 'utf-8-unix))
        (with-temp-file dest
          (insert (json-serialize payload :null-object nil :false-object :json-false))
          (insert "\n"))))
    (princ (format "Rendered %d native Gnus sections from %d local messages.\n"
                   (length sections)
                   (apply #'+ (mapcar (lambda (thread)
                                        (length (alist-get 'messages thread)))
                                      threads))))))

(wc-gnus-capsule-run)
