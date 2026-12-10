(defvar-keymap +lazygit-mode-map
  "<escape>" #'vterm-send-escape)

(define-minor-mode +lazygit-mode
  "Pass keys straight to lazygit."
  :keymap +lazygit-mode-map)

(defun +lazygit--on-exit (buf &rest _)
  "Close the floating frame and buffer when lazygit quits."
  (when (and (buffer-live-p buf)
             (string-prefix-p "*lazygit" (buffer-name buf)))
    (posframe-delete buf)
    (kill-buffer buf)))

(after! vterm
  (add-hook 'vterm-exit-functions #'+lazygit--on-exit))

(defun +lazygit-floating ()
  "Toggle lazygit for the current project in a floating child frame."
  (interactive)
  (unless (display-graphic-p)
    (user-error "Floating frames need a graphical Emacs"))
  (let* ((root (or (doom-project-root) default-directory))
         (name (format "*lazygit: %s*" (abbreviate-file-name root)))
         (buf  (get-buffer name))
         (frame (and buf (buffer-local-value 'posframe--frame buf))))
    (if (and frame (frame-live-p frame) (frame-visible-p frame))
        ;; Already showing: hide it (lazygit keeps running)
        (posframe-hide buf)
      ;; Start lazygit if needed
      (unless (and buf (get-buffer-process buf))
        (when buf (kill-buffer buf))
        (let ((default-directory root)
              (vterm-shell "lazygit"))
          (setq buf (get-buffer-create name))
          (with-current-buffer buf
            (vterm-mode)
            (+lazygit-mode 1)
            (when (fboundp 'evil-emacs-state) (evil-emacs-state)))))
      ;; Show it floating, centered, ~90% of the frame
      (setq frame
            (posframe-show buf
                           :poshandler #'posframe-poshandler-frame-center
                           :width  (floor (* 0.9 (frame-width)))
                           :height (floor (* 0.85 (frame-height)))
                           :border-width 2
                           :border-color (face-foreground 'default nil t)
                           :accept-focus t))
      (when (frame-live-p frame)
        (select-frame-set-input-focus frame)))))

(map! :leader
      :desc "Lazygit (floating)" "g z" #'+lazygit-floating)
