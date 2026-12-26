;;;-*- lexical-binding: t; -*-

(defvar msvc-env/msvc-vcvars
  "C:\\Program Files\\Microsoft Visual Studio\\18\\Community\\VC\\Auxiliary\\Build\\vcvars64.bat"
  "Preferred path to vcvars64.bat. vswhere is used if it does not exist.")

(defvar msvc-env/msvc--base-environment nil
  "Value of `process-environment' before MSVC was first loaded.")

(defvar msvc-env/msvc--process nil)

(defun msvc-env/msvc--find-vcvars ()
  "Return the path to vcvars64.bat, or signal an error."
  (if (file-exists-p msvc-env/msvc-vcvars)
      msvc-env/msvc-vcvars
    (let* ((vswhere (expand-file-name
                     "Microsoft Visual Studio/Installer/vswhere.exe"
                     (getenv "ProgramFiles(x86)")))
           (root (and (file-exists-p vswhere)
                      (car (process-lines
                            vswhere "-latest" "-products" "*"
                            "-requires" "Microsoft.VisualStudio.Component.VC.Tools.x86.x64"
                            "-property" "installationPath"))))
           (vcvars (and root (expand-file-name
                              "VC/Auxiliary/Build/vcvars64.bat" root))))
      (if (and vcvars (file-exists-p vcvars))
          vcvars
        (user-error "Could not find vcvars64.bat")))))

(defun msvc-env/msvc--apply (output base)
  "Apply variables in OUTPUT that differ from environment BASE."
  (dolist (line (split-string output "[\r\n]+" t))
    (when (string-match "\\`\\([^=]+\\)=\\(.*\\)\\'" line)
      (let ((name (match-string 1 line))
            (value (match-string 2 line)))
        (unless (equal value (getenv-internal name base))
          (setenv name value)))))
  (setq exec-path (append (parse-colon-path (getenv "PATH"))
                          (list exec-directory))))

(defun msvc-env/msvc--sentinel (process _event)
  "Load the environment once PROCESS has finished."
  (when (memq (process-status process) '(exit signal))
    (let ((buffer (process-buffer process)))
      (unwind-protect
          (let ((output (with-current-buffer buffer (buffer-string))))
            (if (and (eq (process-status process) 'exit)
                     (zerop (process-exit-status process))
                     ;; vcvars can fail and still exit with 0.
                     (string-match-p "^VCToolsInstallDir=" output))
                (progn
                  (msvc-env/msvc--apply output (process-get process 'base))
                  (message "MSVC environment initialized"))
              (message "MSVC initialization failed: %s" (string-trim output))))
        (kill-buffer buffer)))))

(defun msvc-env/msvc-setup-environment ()
  "Initialize the MSVC environment asynchronously."
  (interactive)
  (if (process-live-p msvc-env/msvc--process)
      (message "MSVC initialization already running")
    (let* ((vcvars (subst-char-in-string ?/ ?\\ (msvc-env/msvc--find-vcvars)))
           (base (or msvc-env/msvc--base-environment
                     (setq msvc-env/msvc--base-environment
                           (copy-sequence process-environment))))
           ;; Always start from the clean environment, so PATH never piles up.
           (process-environment (cons "VSCMD_SKIP_SENDTELEMETRY=1" base)))
      (setq msvc-env/msvc--process
            (make-process
             :name "msvc-environment"
             :buffer (generate-new-buffer " *msvc-env*")
             ;; Separate arguments let Emacs quote only the path.
             :command (list "cmd.exe" "/d" "/c"
                            "call" vcvars ">nul" "&&" "set")
             :connection-type 'pipe
             :noquery t
             :sentinel #'msvc-env/msvc--sentinel))
      (process-put msvc-env/msvc--process 'base base))))

;; load msvc environment on startup
(add-hook 'after-init-hook #'msvc-env/msvc-setup-environment)
