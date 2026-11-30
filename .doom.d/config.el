;;; $DOOMDIR/config.el -*- lexical-binding: t; -*-

;; Place your private configuration here! Remember, you do not need to run 'doom
;; sync' after modifying this file!


;; Some functionality uses this to identify you, e.g. GPG configuration, email
;; clients, file templates and snippets. It is optional.
(setq user-full-name "Yogesh Rathod"
      user-mail-address "yogesh952003@gmail.com")

(setq doom-font (font-spec :family "JetBrainsMono NF" :size 24 :weight 'regular))

;; There are two ways to load a theme. Both assume the theme is installed and
;; available. You can either set `doom-theme' or manually load a theme with the
;; `load-theme' function. This is the default:
(setq doom-theme 'doom-gruvbox)

;; This determines the style of line numbers in effect. If set to `nil', line
;; numbers are disabled. For relative line numbers, set this to `relative'.
(setq display-line-numbers-type t)

;; If you use `org' and don't want your org files in the default location below,
;; change `org-directory'. It must be set before org loads!
(setq org-directory "~/org/")

;; set shell to powershell 7
;; (setq shell-file-name "pwsh"
;;       explicit-shell-file-name "pwsh"
;;       explicit-pwsh-args '("-NoLogo")
;;       shell-command-switch "-Command")
;; set the environment variable for sub-processes
;; (setenv "SHELL" shell-file-name)
;; run vsdev when running M-x compile
;; (defun my/compile-in-pwsh (orig-fn command &rest args)
;;   "Run COMMAND through pwsh with the VS dev environment loaded."
;;   (let ((shell-file-name (or (executable-find "pwsh.exe") "pwsh.exe"))
;;         (shell-command-switch "-Command")
;;         (command (if (string-prefix-p "vsdev;" command)
;;                      command
;;                    (concat "vsdev; " command))))
;;     (apply orig-fn command args)))
;; (advice-add 'compilation-start :around #'my/compile-in-pwsh)

;; eglot performance improvements
;; https://www.jamescherti.com/emacs-eglot-performance/
(after! eglot
  (setq eglot-autoshutdown t)
  (setq eglot-sync-connect nil)
  (setq eglot-events-buffer-config '(:size 0 :format short))
  (setq eglot-max-file-watches 5000)
  ;; Suppress mode-line progress animations
  (setq eglot-report-progress nil)
  ;; Disable automatic code action indicators to reduce background polling
  (setq eglot-code-action-indications nil)
  (add-to-list 'eglot-ignored-server-capabilities :documentOnTypeFormattingProvider)
  (add-to-list 'eglot-ignored-server-capabilities :inlayHintProvider)
  (add-to-list 'eglot-ignored-server-capabilities :documentHighlightProvider)
  (add-to-list 'eglot-ignored-server-capabilities :semanticTokensProvider)
  ;; disable showing error and signature for symbol under cursor
  (add-hook 'eglot-managed-mode-hook
            (lambda ()
              ;; dont display error in modeline for symbol under cursor
              (setq-local eldoc-documentation-functions
                          (remq 'flymake-eldoc-function eldoc-documentation-functions))
              ;; dont display info in modeline for symbol under cursor
              (setq-local eldoc-message-function #'ignore)
              ;; dont display signature in modeline for symbol under cursor
              (setq-local eldoc-documentation-functions
                          (remq 'eglot-signature-eldoc-function eldoc-documentation-functions)))))

;; need to manually add keymaps for textobject
;; will probably remove this once it's fixed in doom emacs upstream
(use-package! evil-textobj-tree-sitter
  :after evil
  :config
  (map! :textobj "C" #'evilnc-inner-commenter #'evilnc-outer-commenter
        :textobj "f"
        (evil-textobj-tree-sitter-get-textobj "function.inner")
        (evil-textobj-tree-sitter-get-textobj "function.outer")
        :textobj "c"
        (evil-textobj-tree-sitter-get-textobj "class.inner")
        (evil-textobj-tree-sitter-get-textobj "class.outer")))

;; don't ask do you want to quit emacs
(setq confirm-kill-emacs nil)

;; don't italicize function/method names
(custom-set-faces!
  '(font-lock-function-name-face :slant normal)
  '(font-lock-function-call-face :slant normal)
  '(font-lock-method-name-face :slant normal)
  '(font-lock-method-call-face :slant normal))

;; disable lsp by default when opening a file
(advice-add #'lsp! :override #'ignore)

;; set grep command to ripgrep (rg)
(setq grep-command "rg --vimgrep . -e ")

;; disable dumb flycheck checkers for c/c++ files
(after! flycheck
  (setq-default flycheck-disabled-checkers
                (append '(c/c++-clang c/c++-gcc c/c++-cppcheck)
                        (default-value 'flycheck-disabled-checkers))))

;; fix c++-ts-mode indentation issues
(defun my--c-ts-leading-preproc-p (node parent &rest _)
  "Non-nil if NODE is in a block whose first statement is a preproc node."
  (and (treesit-node-match-p parent "compound_statement")
       (not (treesit-node-match-p node (rx (or "}" "preproc"))))
       (treesit-node-match-p (treesit-node-child parent 0 'named) "preproc")))

(defun my--c-ts-namespace-child-p (_node parent &rest _)
  "Non-nil if the node being indented is a direct child of a namespace body."
  (and (treesit-node-match-p parent "declaration_list")
       (treesit-node-match-p (treesit-node-parent parent) "namespace_definition")))

(defun my--c-ts-add-indent-rules ()
  "Add extra indent rules ahead of the stock ones.
Docs: https://www.gnu.org/software/emacs/manual/html_node/elisp/Parser_002dbased-Indentation.html
Notes: `treesit-explore-mode' can be very useful to see where you're at in the tree-sitter tree,
       especially paired with `(setq treesit--indent-verbose t)' to debug what rule is being
       applied at a given point."
  (let ((lang (if (derived-mode-p 'c++-ts-mode) 'cpp 'c)))
    (setq-local treesit-simple-indent-rules
                (copy-tree treesit-simple-indent-rules))
    ;; members of a class/struct, except access specifiers and the closing brace
    (push '((and (parent-is "field_declaration_list")
                 (not (node-is "access_specifier"))
                 (not (node-is "}"))
                 (not (node-is "preproc")))
            parent-bol c-ts-indent-offset)
          (alist-get lang treesit-simple-indent-rules))
    ;; do not indent namespace children
    (push '(my--c-ts-namespace-child-p parent-bol 0)
          (alist-get lang treesit-simple-indent-rules))
    ;; statements in a function body that starts with #ifdef ... #endif
    (push '(my--c-ts-leading-preproc-p c-ts-mode--standalone-parent c-ts-indent-offset)
          (alist-get lang treesit-simple-indent-rules))))

;; append the custom indent rules to c-ts-mode-hook and c++-ts-mode-hook
(add-hook 'c-ts-mode-hook #'my--c-ts-add-indent-rules)
(add-hook 'c++-ts-mode-hook #'my--c-ts-add-indent-rules)

;; this variable is needed by package aphelia for some reason
;; aphelia is installed when doom's module (formate +onsave) is enabled
(setq-default c-basic-offset 2)

;; don't cache file names for find-files and stuff
(after! projectile
  (setq projectile-enable-caching nil))

(map! :leader :desc "Open dired" "o d" #'dired-jump)
(map! :leader :desc "Open dired" "o -" #'debug)

;; dont start new workspace when opening emacsclient
(after! persp-mode
  (setq persp-emacsclient-init-frame-behaviour-override -1))
