;;; mmcsheet.lsp  -  MMC drawing sheet library (AutoLISP). Own code, MIT OR Apache-2.0.
;;; Draws a finished sheet from data: frame, view lines, numbered balloons, parts table,
;;; title block and overall dimensions. Runs in CADCraft (window, MCP or cadcraft-cli)
;;; and in AutoCAD / BricsCAD: core AutoLISP only, no ActiveX, no DCL.
;;;
;;; (mmc-sheet SHEET) where SHEET is an association list:
;;;   (frame x0 y0 x1 y1)              paper box, drawing units
;;;   (unit . W)                       sizes are shares of the frame width W
;;;   (title . "...") (job . "...") (scale . "1:2") (date . "...")
;;;   (lines (x1 y1 x2 y2) ...)        view line segments
;;;   (balloons (n ax ay bx by) ...)   number, arrow point on the part, balloon centre
;;;   (parts (n qty "description") ...)
;;;   (dims (x1 y1 x2 y2 dx dy) ...)   two points and the dimension line's position
;;; Layers are made with -LAYER: CADCraft ignores entmake of LAYER records.

(defun mmc-layer (name color)
  (command "_.-layer" "_m" name "_c" (itoa color) "" ""))

(defun mmc-line (a b lay)
  (entmake (list '(0 . "LINE") (cons 8 lay) (cons 10 a) (cons 11 b))))

(defun mmc-text (p h s lay just)   ; just: 0 left, 1 centre, 2 right; middle vertically
  (entmake (list '(0 . "TEXT") (cons 8 lay) (cons 10 p) (cons 11 p) (cons 40 h)
                 (cons 1 s) (cons 72 just) '(73 . 2))))

(defun mmc-box (x0 y0 x1 y1 lay)
  (mmc-line (list x0 y0) (list x1 y0) lay) (mmc-line (list x1 y0) (list x1 y1) lay)
  (mmc-line (list x1 y1) (list x0 y1) lay) (mmc-line (list x0 y1) (list x0 y0) lay))

(defun mmc-get (key sheet) (cdr (assoc key sheet)))

(defun mmc-balloon (n a c r lay / ang tip)
  (setq ang (angle c a))
  (mmc-line (polar c ang r) a lay)
  ;; small solid dot on the part, as the 2D face rules ask
  (entmake (list '(0 . "CIRCLE") (cons 8 lay) (cons 10 a) (cons 40 (* r 0.12))))
  (entmake (list '(0 . "CIRCLE") (cons 8 lay) (cons 10 c) (cons 40 r)))
  (mmc-text c (* r 1.0) (itoa n) lay 1))

(defun mmc-sheet (sheet / fr x0 y0 x1 y1 w r th tx0 ty row cols i)
  (setvar "CMDECHO" 0)
  (mmc-layer "MMC-FRAME" 7) (mmc-layer "MMC-VIEW" 7) (mmc-layer "MMC-BALLOON" 7)
  (mmc-layer "MMC-TABLE" 7) (mmc-layer "MMC-DIM" 7)
  (setq fr (mmc-get 'frame sheet) x0 (nth 0 fr) y0 (nth 1 fr) x1 (nth 2 fr) y1 (nth 3 fr)
        w (- x1 x0) r (* w 0.016) th (* w 0.011))
  ;; frame
  (mmc-box x0 y0 x1 y1 "MMC-FRAME")
  ;; view
  (foreach s (mmc-get 'lines sheet)
    (mmc-line (list (nth 0 s) (nth 1 s)) (list (nth 2 s) (nth 3 s)) "MMC-VIEW"))
  ;; balloons
  (foreach b (mmc-get 'balloons sheet)
    (mmc-balloon (nth 0 b) (list (nth 1 b) (nth 2 b)) (list (nth 3 b) (nth 4 b)) r "MMC-BALLOON"))
  ;; title block, bottom right: 0.40 W wide, 4 rows
  (setq tx0 (- x1 (* w 0.40)) row (* th 2.4))
  (mmc-box tx0 y0 x1 (+ y0 (* 4 row)) "MMC-TABLE")
  (setq i 1)
  (repeat 3 (mmc-line (list tx0 (+ y0 (* i row))) (list x1 (+ y0 (* i row))) "MMC-TABLE") (setq i (1+ i)))
  (mmc-text (list (/ (+ tx0 x1) 2) (+ y0 (* 3.5 row))) (* th 1.4) (mmc-get 'title sheet) "MMC-TABLE" 1)
  (mmc-text (list (/ (+ tx0 x1) 2) (+ y0 (* 2.5 row))) th (mmc-get 'job sheet) "MMC-TABLE" 1)
  (mmc-text (list (+ tx0 th) (+ y0 (* 1.5 row))) th (strcat "SCALE " (mmc-get 'scale sheet)) "MMC-TABLE" 0)
  (mmc-text (list (- x1 th) (+ y0 (* 1.5 row))) th (mmc-get 'date sheet) "MMC-TABLE" 2)
  (mmc-text (list (/ (+ tx0 x1) 2) (+ y0 (* 0.5 row))) (* th 0.8) "MADE BY MMC FROM CAD - DO NOT SCALE" "MMC-TABLE" 1)
  ;; parts table, top right: NO | QTY | DESCRIPTION
  (setq ty y1 cols (list tx0 (+ tx0 (* th 4)) (+ tx0 (* th 8)) x1))
  (mmc-box tx0 (- ty (* row (1+ (length (mmc-get 'parts sheet))))) x1 ty "MMC-TABLE")
  (mmc-text (list (/ (+ (nth 0 cols) (nth 1 cols)) 2) (- ty (* row 0.5))) th "NO" "MMC-TABLE" 1)
  (mmc-text (list (/ (+ (nth 1 cols) (nth 2 cols)) 2) (- ty (* row 0.5))) th "QTY" "MMC-TABLE" 1)
  (mmc-text (list (+ (nth 2 cols) th) (- ty (* row 0.5))) th "DESCRIPTION" "MMC-TABLE" 0)
  (foreach p (mmc-get 'parts sheet)
    (setq ty (- ty row))
    (mmc-line (list tx0 ty) (list x1 ty) "MMC-TABLE")
    (mmc-text (list (/ (+ (nth 0 cols) (nth 1 cols)) 2) (- ty (* row 0.5))) th (itoa (nth 0 p)) "MMC-TABLE" 1)
    (mmc-text (list (/ (+ (nth 1 cols) (nth 2 cols)) 2) (- ty (* row 0.5))) th (itoa (nth 1 p)) "MMC-TABLE" 1)
    (mmc-text (list (+ (nth 2 cols) th) (- ty (* row 0.5))) th (nth 2 p) "MMC-TABLE" 0))
  (foreach c (list (nth 1 cols) (nth 2 cols))
    (mmc-line (list c y1) (list c ty) "MMC-TABLE"))
  ;; dimensions
  (setvar "DIMTXT" th) (setvar "DIMASZ" th) (setvar "DIMEXO" (* th 0.5))
  (setvar "DIMEXE" (* th 0.5)) (setvar "DIMGAP" (* th 0.3)) (setvar "DIMDEC" 0)
  (command "_.-layer" "_s" "MMC-DIM" "")
  (foreach d (mmc-get 'dims sheet)
    (command "_.dimlinear" (list (nth 0 d) (nth 1 d)) (list (nth 2 d) (nth 3 d))
             (list (nth 4 d) (nth 5 d))))
  (command "_.-layer" "_s" "0" "")
  (command "_.zoom" "_e")
  (princ))

(defun c:mmcsheet-help ()
  (princ "\n(mmc-sheet SHEET): see the header of mmcsheet.lsp for the data shape.")
  (princ))
