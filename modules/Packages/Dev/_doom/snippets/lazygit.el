(defconst +lazygit-frame-name "lazygit-float")

(defvar-keymap +lazygit-mode-map
  "<escape>" #'vterm-send-escape)

(define-minor-mode +lazygit-mode
  "Pass keys straight to lazygit."
  :keymap +lazygit-mode-map)

(defun +lazygit--frames (buf)
  "Live lazygit frames showing BUF."
  (seq-filter (lambda (f)
                (and (equal (frame-parameter f 'name) +lazygit-frame-name)
                     (get-buffer-window buf f)))
              (frame-list)))

(defun +lazygit--on-exit (buf &rest _)
  "Close the floating frame and buffer when lazygit quits."
  (when (and (buffer-live-p buf)
             (string-prefix-p "*lazygit" (buffer-name buf)))
    (mapc #'delete-frame (+lazygit--frames buf))
    (kill-buffer buf)))

(after! vterm
  (add-hook 'vterm-exit-functions #'+lazygit--on-exit))

(defun +lazygit-floating ()
  "Toggle lazygit for the current project in a floating window."
  (interactive)
  (unless (display-graphic-p)
    (user-error "The floating window needs a graphical Emacs"))
  (let* ((root (or (doom-project-root) default-directory))
         (name (format "*lazygit: %s*" (abbreviate-file-name root)))
         (buf  (get-buffer name))
         (frames (and buf (+lazygit--frames buf))))
    (if frames
        ;; Already open: close the window (lazygit keeps running)
        (mapc #'delete-frame frames)
      ;; Start lazygit if needed
      (unless (and buf (get-buffer-process buf))
        (when buf (kill-buffer buf))
        (let ((default-directory root)
              (vterm-shell "lazygit"))
          (setq buf (get-buffer-create name))
          (with-current-buffer buf
            (vterm-mode)
            (+lazygit-mode 1)
            (when (fboundp 'evil-emacs-state) (evil-emacs-state))
            (when (fboundp 'hide-mode-line-mode) (hide-mode-line-mode 1)))))
      (let ((frame (make-frame `((name . ,+lazygit-frame-name)
                                 (unsplittable . t)
                                 (menu-bar-lines . 0)
                                 (tool-bar-lines . 0)
                                 (vertical-scroll-bars . nil)))))
        (with-selected-frame frame
          (switch-to-buffer buf)
          (delete-other-windows))
        (select-frame-set-input-focus frame)))))

(map! :leader
      :desc "Lazygit (floating)" "g z" #'+lazygit-floating)
