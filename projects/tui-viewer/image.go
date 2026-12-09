package main

import (
	"fmt"
	"image"
	"image/color"
	"image/draw"
	"image/png"
	"io"
	"math"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"sync"

	"github.com/blacktop/go-termimg"
	xdraw "golang.org/x/image/draw"
)

func cropImage(img image.Image, top, bottom, left, right float64) image.Image {
	if top == 0 && bottom == 0 && left == 0 && right == 0 {
		return img
	}
	b := img.Bounds()
	w, h := b.Dx(), b.Dy()
	x0 := b.Min.X + int(float64(w)*left)
	x1 := b.Max.X - int(float64(w)*right)
	y0 := b.Min.Y + int(float64(h)*top)
	y1 := b.Max.Y - int(float64(h)*bottom)
	if x1 <= x0 || y1 <= y0 {
		return img
	}
	type subImager interface {
		SubImage(r image.Rectangle) image.Image
	}
	if si, ok := img.(subImager); ok {
		return si.SubImage(image.Rect(x0, y0, x1, y1))
	}
	dst := image.NewRGBA(image.Rect(0, 0, x1-x0, y1-y0))
	draw.Draw(dst, dst.Bounds(), img, image.Pt(x0, y0), draw.Src)
	return dst
}

func (d *DocumentViewer) renderPageImage(pageNum, maxWidth, maxHeight int) int {
	return d.renderPageImageAligned(pageNum, maxWidth, maxHeight, "center")
}

func (d *DocumentViewer) renderPageImageAligned(pageNum, maxWidth, maxHeight int, align string) int {
	if maxHeight <= 0 {
		return 0
	}

	termType := d.detectTerminalType()

	if termType == "alacritty" || termType == "unknown" {
		if _, err := exec.LookPath("ueberzugpp"); err == nil {
			imagePath, _, _, _, _, err := d.savePageAsImage(pageNum, maxWidth, maxHeight, termType)
			if err == nil {
				if d.renderWithUeberzug(imagePath, 0, 0, maxWidth, maxHeight) {
					return maxHeight
				}
			}
		}

		img, err := d.renderPageToImage(pageNum, maxWidth, maxHeight, termType)
		if err != nil {
			return 0
		}
		img = cropImage(img, d.cropTop, d.cropBottom, d.cropLeft, d.cropRight)
		return d.renderWithBlockCharacters(img, maxWidth, maxHeight)
	}

	imagePath, actualHeight, imageWidthInChars, actualPixelWidth, actualPixelHeight, err := d.savePageAsImage(pageNum, maxWidth, maxHeight, termType)
	if err != nil {
		return 0
	}
	defer os.Remove(imagePath)

	var horizontalOffset int
	switch align {
	case "right":
		horizontalOffset = maxWidth - imageWidthInChars
	case "left":
		horizontalOffset = 0
	default:
		horizontalOffset = (maxWidth - imageWidthInChars) / 2
	}
	if horizontalOffset < 0 {
		horizontalOffset = 0
	}

	return d.renderWithTermImg(imagePath, actualHeight, horizontalOffset, imageWidthInChars, actualPixelWidth, actualPixelHeight, termType)
}

func (d *DocumentViewer) renderWithBlockCharacters(img image.Image, maxWidth, maxHeight int) int {
	bounds := img.Bounds()
	imgW := bounds.Dx()
	imgH := bounds.Dy()

	cellW, cellH := d.getTerminalCellSize()
	charAspect := cellW / cellH
	if charAspect == 0 {
		charAspect = 0.5
	}

	imgAspect := float64(imgW) / float64(imgH)

	var targetW, targetH int
	targetW = maxWidth
	targetH = int(float64(targetW)/imgAspect*charAspect + 0.5)

	if targetH > maxHeight {
		targetH = maxHeight
		targetW = int(float64(targetH)*imgAspect/charAspect + 0.5)
	}

	if targetW <= 0 || targetH <= 0 {
		return 0
	}

	resized := d.resizeImage(img, targetW*2, targetH*2)
	b := resized.Bounds()

	horizontalOffset := (maxWidth - targetW) / 2
	if horizontalOffset < 0 {
		horizontalOffset = 0
	}

	offsetStr := strings.Repeat(" ", horizontalOffset)

	quadrants := []rune{
		' ', '▘', '▝', '▀',
		'▖', '▌', '▞', '▛',
		'▗', '▚', '▐', '▜',
		'▄', '▙', '▟', '█',
	}

	for y := b.Min.Y; y < b.Max.Y; y += 2 {
		fmt.Print(offsetStr)
		for x := b.Min.X; x < b.Max.X; x += 2 {
			c00 := resized.At(x, y)
			c10 := resized.At(x+1, y)
			c01 := resized.At(x, y+1)
			c11 := resized.At(x+1, y+1)

			lum := func(c color.Color) float64 {
				r, g, b, _ := c.RGBA()
				return 0.299*float64(r) + 0.587*float64(g) + 0.114*float64(b)
			}

			l00 := lum(c00)
			l10 := lum(c10)
			l01 := lum(c01)
			l11 := lum(c11)

			avgLum := (l00 + l10 + l01 + l11) / 4.0

			var mask int
			var fgR, fgG, fgB, fgCount uint64
			var bgR, bgG, bgB, bgCount uint64

			updateColor := func(c color.Color, isFG bool) {
				r, g, b, _ := c.RGBA()
				if isFG {
					fgR += uint64(r >> 8)
					fgG += uint64(g >> 8)
					fgB += uint64(b >> 8)
					fgCount++
				} else {
					bgR += uint64(r >> 8)
					bgG += uint64(g >> 8)
					bgB += uint64(b >> 8)
					bgCount++
				}
			}

			if l00 >= avgLum {
				mask |= 1
				updateColor(c00, true)
			} else {
				updateColor(c00, false)
			}
			if l10 >= avgLum {
				mask |= 2
				updateColor(c10, true)
			} else {
				updateColor(c10, false)
			}
			if l01 >= avgLum {
				mask |= 4
				updateColor(c01, true)
			} else {
				updateColor(c01, false)
			}
			if l11 >= avgLum {
				mask |= 8
				updateColor(c11, true)
			} else {
				updateColor(c11, false)
			}

			if fgCount > 0 {
				fgR /= fgCount
				fgG /= fgCount
				fgB /= fgCount
			}
			if bgCount > 0 {
				bgR /= bgCount
				bgG /= bgCount
				bgB /= bgCount
			}

			fmt.Printf("\033[38;2;%d;%d;%dm\033[48;2;%d;%d;%dm%c",
				fgR, fgG, fgB,
				bgR, bgG, bgB,
				quadrants[mask])
		}
		fmt.Print("\033[0m\r\n")
	}

	return targetH
}

func (d *DocumentViewer) resizeImage(img image.Image, width, height int) image.Image {
	dst := image.NewRGBA(image.Rect(0, 0, width, height))
	xdraw.CatmullRom.Scale(dst, dst.Bounds(), img, img.Bounds(), draw.Src, nil)
	return dst
}

func (d *DocumentViewer) savePageAsImage(pageNum, termWidth, termHeight int, termType string) (string, int, int, int, int, error) {
	if err := os.MkdirAll(d.tempDir, 0o755); err != nil {
		return "", 0, 0, 0, 0, err
	}

	pixelsPerChar, pixelsPerLine := d.getTerminalCellSize()

	horizontalPadding := 0
	verticalPadding := 1
	effectiveWidth := termWidth - horizontalPadding
	effectiveHeight := termHeight - verticalPadding

	scale := d.scaleFactor
	if scale == 0 {
		scale = 1.0
	}

	targetPixelWidth := int(float64(effectiveWidth) * pixelsPerChar * scale)
	targetPixelHeight := int(float64(effectiveHeight) * pixelsPerLine * scale)

	testImg, err := d.doc.ImageDPI(pageNum, 72.0)
	if err != nil {
		return "", 0, 0, 0, 0, err
	}
	testBounds := testImg.Bounds()
	pageWidthAt72 := testBounds.Dx()
	pageHeightAt72 := testBounds.Dy()
	aspectRatio := float64(pageHeightAt72) / float64(pageWidthAt72)

	var finalWidth, finalHeight int
	switch d.fitMode {
	case "height":
		finalHeight = targetPixelHeight
		finalWidth = int(float64(finalHeight) / aspectRatio)
		if finalWidth > targetPixelWidth {
			finalWidth = targetPixelWidth
			finalHeight = int(float64(finalWidth) * aspectRatio)
		}
	case "width":
		finalWidth = targetPixelWidth
		finalHeight = int(float64(finalWidth) * aspectRatio)
	default:
		finalWidth = targetPixelWidth
		finalHeight = int(float64(finalWidth) * aspectRatio)
		if finalHeight > targetPixelHeight {
			finalHeight = targetPixelHeight
			finalWidth = int(float64(finalHeight) / aspectRatio)
		}
	}

	dpiForWidth := float64(finalWidth) / float64(pageWidthAt72) * 72.0
	dpiForHeight := float64(finalHeight) / float64(pageHeightAt72) * 72.0
	dpi := dpiForWidth
	if dpiForHeight < dpi {
		dpi = dpiForHeight
	}

	if dpi < 36 {
		dpi = 36
	}
	maxDPI := 400.0
	if termType == "alacritty" || termType == "unknown" {
		maxDPI = 600.0
	} else if termType == "kitty" || termType == "wezterm" || termType == "iterm2" {
		maxDPI = 400.0
	} else {
		maxDPI = 200.0
	}
	if dpi > maxDPI {
		dpi = maxDPI
	}

	img, err := d.doc.ImageDPI(pageNum, dpi)
	if err != nil {
		return "", 0, 0, 0, 0, err
	}

	var finalImg image.Image = img
	switch d.darkMode {
	case "smart":
		finalImg = smartInvert(img)
	case "invert":
		finalImg = simpleInvert(img)
	}

	finalImg = cropImage(finalImg, d.cropTop, d.cropBottom, d.cropLeft, d.cropRight)

	bounds := finalImg.Bounds()
	actualWidth := bounds.Dx()
	actualHeight := bounds.Dy()

	actualLines := int(float64(actualHeight)/pixelsPerLine) + 1
	if actualLines > termHeight {
		actualLines = termHeight
	}

	imageWidthInChars := int(float64(actualWidth)/pixelsPerChar) + 1

	filename := fmt.Sprintf("page_%d.png", pageNum)
	imagePath := filepath.Join(d.tempDir, filename)

	file, err := os.Create(imagePath)
	if err != nil {
		return "", 0, 0, 0, 0, err
	}
	defer file.Close()

	err = png.Encode(file, finalImg)
	if err != nil {
		os.Remove(imagePath)
		return "", 0, 0, 0, 0, err
	}

	return imagePath, actualLines, imageWidthInChars, actualWidth, actualHeight, nil
}

func (d *DocumentViewer) renderPageToImage(pageNum, termWidth, termHeight int, termType string) (image.Image, error) {
	isBlock := termType == "alacritty" || termType == "unknown"

	pixelsPerChar, pixelsPerLine := d.getTerminalCellSize()

	horizontalPadding := 4
	verticalPadding := 3
	effectiveWidth := termWidth - horizontalPadding
	effectiveHeight := termHeight - verticalPadding

	scale := d.scaleFactor
	if scale == 0 {
		scale = 1.0
	}

	targetPixelWidth := int(float64(effectiveWidth) * pixelsPerChar * scale)
	targetPixelHeight := int(float64(effectiveHeight) * pixelsPerLine * scale)

	if isBlock {
		// Use higher DPI for block rendering to capture more detail before downscaling
		return d.doc.ImageDPI(pageNum, 600.0)
	}

	testImg, err := d.doc.ImageDPI(pageNum, 72.0)
	if err != nil {
		return nil, err
	}
	testBounds := testImg.Bounds()
	pageWidthAt72 := testBounds.Dx()
	pageHeightAt72 := testBounds.Dy()
	aspectRatio := float64(pageHeightAt72) / float64(pageWidthAt72)

	var finalWidth, finalHeight int
	switch d.fitMode {
	case "height":
		finalHeight = targetPixelHeight
		finalWidth = int(float64(finalHeight) / aspectRatio)
		if finalWidth > targetPixelWidth {
			finalWidth = targetPixelWidth
			finalHeight = int(float64(finalWidth) * aspectRatio)
		}
	case "width":
		finalWidth = targetPixelWidth
		finalHeight = int(float64(finalWidth) * aspectRatio)
	default:
		finalWidth = targetPixelWidth
		finalHeight = int(float64(finalWidth) * aspectRatio)
		if finalHeight > targetPixelHeight {
			finalHeight = targetPixelHeight
			finalWidth = int(float64(finalHeight) / aspectRatio)
		}
	}

	dpiForWidth := float64(finalWidth) / float64(pageWidthAt72) * 72.0
	dpiForHeight := float64(finalHeight) / float64(pageHeightAt72) * 72.0
	dpi := dpiForWidth
	if dpiForHeight < dpi {
		dpi = dpiForHeight
	}

	if dpi < 36 {
		dpi = 36
	}
	maxDPI := 400.0
	if termType == "alacritty" || termType == "unknown" {
		maxDPI = 600.0
	} else if termType == "kitty" || termType == "wezterm" || termType == "iterm2" {
		maxDPI = 400.0
	} else {
		maxDPI = 200.0
	}
	if dpi > maxDPI {
		dpi = maxDPI
	}

	img, err := d.doc.ImageDPI(pageNum, dpi)
	if err != nil {
		return nil, err
	}

	switch d.darkMode {
	case "smart":
		return smartInvert(img), nil
	case "invert":
		return simpleInvert(img), nil
	}
	return img, nil
}

func (d *DocumentViewer) renderDualComposite(page1, page2 int, hasPage2 bool, termWidth, termHeight int, layout string, gap int) int {
	if termHeight <= 0 {
		return 0
	}

	termType := d.detectTerminalType()
	pixelsPerChar, pixelsPerLine := d.getTerminalCellSize()

	var img1W, img2W int
	var img1H, img2H int

	if layout == "vertical" {
		img1H = termHeight / 2
		img2H = img1H
		img1W = termWidth
		img2W = termWidth
	} else {
		img1W = termWidth / 2
		img2W = termWidth - img1W
		img1H = termHeight
		img2H = termHeight
	}

	page1Img, err := d.renderPageToImage(page1, img1W, img1H, termType)
	if err != nil {
		return 0
	}
	page1Img = cropImage(page1Img, d.cropTop, d.cropBottom, d.cropLeft, d.cropRight)

	var page2Img image.Image
	if hasPage2 {
		page2Img, err = d.renderPageToImage(page2, img2W, img2H, termType)
		if err != nil {
			return 0
		}
		page2Img = cropImage(page2Img, d.cropTop, d.cropBottom, d.cropLeft, d.cropRight)
	}

	b1 := page1Img.Bounds()

	var composite *image.RGBA
	var compositeW, compositeH int

	if layout == "vertical" {
		compositeW = b1.Dx()
		compositeH = b1.Dy() + gap
		if page2Img != nil {
			b2 := page2Img.Bounds()
			if b2.Dx() > compositeW {
				compositeW = b2.Dx()
			}
			compositeH += b2.Dy()
		}

		bgColor := color.RGBA{255, 255, 255, 255}
		if d.darkMode != "" {
			bgColor = color.RGBA{30, 30, 30, 255}
		}
		composite = image.NewRGBA(image.Rect(0, 0, compositeW, compositeH))
		draw.Draw(composite, composite.Bounds(), &image.Uniform{bgColor}, image.Point{}, draw.Src)

		x1 := (compositeW - b1.Dx()) / 2
		draw.Draw(composite, image.Rect(x1, 0, x1+b1.Dx(), b1.Dy()), page1Img, b1.Min, draw.Over)

		if page2Img != nil {
			b2 := page2Img.Bounds()
			x2 := (compositeW - b2.Dx()) / 2
			y2 := b1.Dy() + gap
			draw.Draw(composite, image.Rect(x2, y2, x2+b2.Dx(), y2+b2.Dy()), page2Img, b2.Min, draw.Over)
		}
	} else {
		compositeH = b1.Dy()
		compositeW = b1.Dx() + gap
		if page2Img != nil {
			b2 := page2Img.Bounds()
			if b2.Dy() > compositeH {
				compositeH = b2.Dy()
			}
			compositeW += b2.Dx()
		}

		bgColor := color.RGBA{255, 255, 255, 255}
		if d.darkMode != "" {
			bgColor = color.RGBA{30, 30, 30, 255}
		}
		composite = image.NewRGBA(image.Rect(0, 0, compositeW, compositeH))
		draw.Draw(composite, composite.Bounds(), &image.Uniform{bgColor}, image.Point{}, draw.Src)

		y1 := (compositeH - b1.Dy()) / 2
		draw.Draw(composite, image.Rect(0, y1, b1.Dx(), y1+b1.Dy()), page1Img, b1.Min, draw.Over)

		if page2Img != nil {
			b2 := page2Img.Bounds()
			x2 := b1.Dx() + gap
			y2 := (compositeH - b2.Dy()) / 2
			draw.Draw(composite, image.Rect(x2, y2, x2+b2.Dx(), y2+b2.Dy()), page2Img, b2.Min, draw.Over)
		}
	}

	if termType == "alacritty" || termType == "unknown" {
		return d.renderWithBlockCharacters(composite, termWidth, termHeight)
	}

	if err := os.MkdirAll(d.tempDir, 0o755); err != nil {
		return 0
	}
	imagePath := filepath.Join(d.tempDir, "dual.png")
	file, err := os.Create(imagePath)
	if err != nil {
		return 0
	}
	if err := png.Encode(file, composite); err != nil {
		file.Close()
		os.Remove(imagePath)
		return 0
	}
	file.Close()
	defer os.Remove(imagePath)

	actualLines := int(float64(compositeH)/pixelsPerLine) + 1
	if actualLines > termHeight {
		actualLines = termHeight
	}
	imageWidthInChars := int(float64(compositeW)/pixelsPerChar) + 1

	horizontalOffset := (termWidth - imageWidthInChars) / 2
	if horizontalOffset < 0 {
		horizontalOffset = 0
	}

	return d.renderWithTermImg(imagePath, actualLines, horizontalOffset, imageWidthInChars, compositeW, compositeH, termType)
}

func (d *DocumentViewer) renderHalfPage(pageNum, termWidth, termHeight int, isBottom bool) int {
	if termHeight <= 0 {
		return 0
	}

	termType := d.detectTerminalType()
	pixelsPerChar, pixelsPerLine := d.getTerminalCellSize()

	testImg, err := d.doc.ImageDPI(pageNum, 72.0)
	if err != nil {
		return 0
	}
	pageHeightAt72 := testImg.Bounds().Dy()

	targetCropPixels := float64(termHeight) * pixelsPerLine
	targetFullPixels := targetCropPixels / 0.55

	scale := d.scaleFactor
	if scale == 0 {
		scale = 1.0
	}
	dpi := targetFullPixels / float64(pageHeightAt72) * 72.0 * scale

	if dpi < 36 {
		dpi = 36
	}
	maxDPI := 400.0
	if termType == "alacritty" || termType == "unknown" {
		maxDPI = 600.0
	} else if termType == "kitty" || termType == "wezterm" || termType == "iterm2" {
		maxDPI = 400.0
	} else {
		maxDPI = 200.0
	}
	if dpi > maxDPI {
		dpi = maxDPI
	}

	rawImg, err := d.doc.ImageDPI(pageNum, dpi)
	if err != nil {
		return 0
	}

	var img image.Image = rawImg
	switch d.darkMode {
	case "smart":
		img = smartInvert(rawImg)
	case "invert":
		img = simpleInvert(rawImg)
	}

	bounds := img.Bounds()
	fullH := bounds.Dy()
	fullW := bounds.Dx()

	targetCropH := int(targetCropPixels)
	cropH := fullH * 55 / 100
	if cropH < targetCropH && targetCropH <= fullH {
		cropH = targetCropH
	}
	if cropH <= 0 || cropH > fullH {
		cropH = fullH
	}

	var cropY int
	if isBottom {
		cropY = fullH - cropH
	}

	cropped := image.NewRGBA(image.Rect(0, 0, fullW, cropH))
	draw.Draw(cropped, cropped.Bounds(), img, image.Pt(bounds.Min.X, bounds.Min.Y+cropY), draw.Src)

	var userTop, userBottom float64
	if isBottom {
		userBottom = d.cropBottom
	} else {
		userTop = d.cropTop
	}
	var croppedImg image.Image = cropped
	croppedImg = cropImage(croppedImg, userTop, userBottom, d.cropLeft, d.cropRight)

	if termType == "alacritty" || termType == "unknown" {
		return d.renderWithBlockCharacters(croppedImg, termWidth, termHeight)
	}

	if err := os.MkdirAll(d.tempDir, 0o755); err != nil {
		return 0
	}
	imagePath := filepath.Join(d.tempDir, "half.png")
	file, err := os.Create(imagePath)
	if err != nil {
		return 0
	}
	if err := png.Encode(file, croppedImg); err != nil {
		file.Close()
		os.Remove(imagePath)
		return 0
	}
	file.Close()
	defer os.Remove(imagePath)

	cb := croppedImg.Bounds()
	finalW := cb.Dx()
	finalH := cb.Dy()

	actualLines := int(float64(finalH)/pixelsPerLine) + 1
	if actualLines > termHeight {
		actualLines = termHeight
	}
	imageWidthInChars := int(float64(finalW)/pixelsPerChar) + 1

	horizontalOffset := (termWidth - imageWidthInChars) / 2
	if horizontalOffset < 0 {
		horizontalOffset = 0
	}

	return d.renderWithTermImg(imagePath, actualLines, horizontalOffset, imageWidthInChars, finalW, finalH, termType)
}

func (d *DocumentViewer) renderWithUeberzug(imagePath string, x, y, w, h int) bool {
	// Check if process is already running and hasn't exited
	if d.uzProcess != nil && d.uzProcess.ProcessState != nil && d.uzProcess.ProcessState.Exited() {
		d.uzProcess = nil
		d.uzIn = nil
	}

	if d.uzProcess == nil {
		d.uzProcess = exec.Command("ueberzugpp", "layer")
		stdin, err := d.uzProcess.StdinPipe()
		if err != nil {
			return false
		}
		d.uzIn = stdin
		if err := d.uzProcess.Start(); err != nil {
			d.uzProcess = nil
			d.uzIn = nil
			return false
		}
	}

	// Double check that we have a valid stdin
	if d.uzIn == nil {
		return false
	}

	cmd := fmt.Sprintf(`{"action":"add","identifier":"page","path":"%s","x":%d,"y":%d,"width":%d,"height":%d,"scaler":"fit_contain"}`+"\n",
		imagePath, x, y, w, h)
	_, err := io.WriteString(d.uzIn, cmd)
	if err != nil {
		// If write fails, process might have died
		d.uzProcess = nil
		d.uzIn = nil
		return false
	}
	return true
}

func (d *DocumentViewer) clearUeberzug() {
	if d.uzIn != nil {
		cmd := `{"action":"remove","identifier":"page"}` + "\n"
		io.WriteString(d.uzIn, cmd)
	}
}

func (d *DocumentViewer) renderWithTermImg(imagePath string, estimatedLines int, horizontalOffset int, widthChars int, pixelWidth int, pixelHeight int, termType string) int {
	if horizontalOffset > 0 {
		fmt.Printf("\033[%dC", horizontalOffset)
	}

	img, err := termimg.Open(imagePath)
	if err != nil {
		return 0
	}

	if termType == "kitty" || termType == "wezterm" || termType == "iterm2" {
		err = img.Width(widthChars).Height(estimatedLines).Scale(termimg.ScaleNone).Print()
	} else {
		err = img.WidthPixels(pixelWidth).HeightPixels(pixelHeight).Scale(termimg.ScaleFit).Print()
	}

	if err != nil {
		return 0
	}

	return estimatedLines
}

func smartInvert(src image.Image) image.Image {
	bounds := src.Bounds()
	dst := image.NewRGBA(bounds)
	height := bounds.Dy()
	if height <= 0 || bounds.Dx() <= 0 {
		return dst
	}

	workers := runtime.NumCPU()
	workers = min(workers, height)
	chunkSize := (height + workers - 1) / workers

	invertPixel := func(r8, g8, b8, a uint8, dstOffset int) {
		h, s, l := rgbToHSL(float64(r8)/255.0, float64(g8)/255.0, float64(b8)/255.0)
		l = 0.12 + (1.0-l)*0.88
		nr, ng, nb := hslToRGB(h, s, l)

		dst.Pix[dstOffset+0] = uint8(nr * 255)
		dst.Pix[dstOffset+1] = uint8(ng * 255)
		dst.Pix[dstOffset+2] = uint8(nb * 255)
		dst.Pix[dstOffset+3] = a
	}

	var wg sync.WaitGroup
	for startY := bounds.Min.Y; startY < bounds.Max.Y; startY += chunkSize {
		endY := min(startY+chunkSize, bounds.Max.Y)

		wg.Add(1)
		go func(startY, endY int) {
			defer wg.Done()

			switch img := src.(type) {
			case *image.RGBA:
				for y := startY; y < endY; y++ {
					for x := bounds.Min.X; x < bounds.Max.X; x++ {
						srcOffset := img.PixOffset(x, y)
						dstOffset := dst.PixOffset(x, y)
						invertPixel(
							img.Pix[srcOffset+0],
							img.Pix[srcOffset+1],
							img.Pix[srcOffset+2],
							img.Pix[srcOffset+3],
							dstOffset,
						)
					}
				}
			case *image.Gray:
				for y := startY; y < endY; y++ {
					for x := bounds.Min.X; x < bounds.Max.X; x++ {
						gray := img.Pix[img.PixOffset(x, y)]
						invertPixel(gray, gray, gray, 255, dst.PixOffset(x, y))
					}
				}
			default:
				for y := startY; y < endY; y++ {
					for x := bounds.Min.X; x < bounds.Max.X; x++ {
						r, g, b, a := src.At(x, y).RGBA()
						invertPixel(uint8(r>>8), uint8(g>>8), uint8(b>>8), uint8(a>>8), dst.PixOffset(x, y))
					}
				}
			}
		}(startY, endY)
	}
	wg.Wait()

	return dst
}

func simpleInvert(src image.Image) image.Image {
	bounds := src.Bounds()
	dst := image.NewRGBA(bounds)
	height := bounds.Dy()
	if height <= 0 || bounds.Dx() <= 0 {
		return dst
	}

	workers := runtime.NumCPU()
	workers = min(workers, height)
	chunkSize := (height + workers - 1) / workers

	invertPixel := func(r8, g8, b8, a uint8, dstOffset int) {
		dst.Pix[dstOffset+0] = uint8(30 + (255-int(r8))*225/255)
		dst.Pix[dstOffset+1] = uint8(30 + (255-int(g8))*225/255)
		dst.Pix[dstOffset+2] = uint8(30 + (255-int(b8))*225/255)
		dst.Pix[dstOffset+3] = a
	}

	var wg sync.WaitGroup
	for startY := bounds.Min.Y; startY < bounds.Max.Y; startY += chunkSize {
		endY := min(startY+chunkSize, bounds.Max.Y)

		wg.Add(1)
		go func(startY, endY int) {
			defer wg.Done()

			switch img := src.(type) {
			case *image.RGBA:
				for y := startY; y < endY; y++ {
					for x := bounds.Min.X; x < bounds.Max.X; x++ {
						srcOffset := img.PixOffset(x, y)
						invertPixel(
							img.Pix[srcOffset+0],
							img.Pix[srcOffset+1],
							img.Pix[srcOffset+2],
							img.Pix[srcOffset+3],
							dst.PixOffset(x, y),
						)
					}
				}
			case *image.Gray:
				for y := startY; y < endY; y++ {
					for x := bounds.Min.X; x < bounds.Max.X; x++ {
						gray := img.Pix[img.PixOffset(x, y)]
						invertPixel(gray, gray, gray, 255, dst.PixOffset(x, y))
					}
				}
			default:
				for y := startY; y < endY; y++ {
					for x := bounds.Min.X; x < bounds.Max.X; x++ {
						r, g, b, a := src.At(x, y).RGBA()
						invertPixel(uint8(r>>8), uint8(g>>8), uint8(b>>8), uint8(a>>8), dst.PixOffset(x, y))
					}
				}
			}
		}(startY, endY)
	}
	wg.Wait()

	return dst
}

func rgbToHSL(r, g, b float64) (h, s, l float64) {
	max := math.Max(r, math.Max(g, b))
	min := math.Min(r, math.Min(g, b))
	l = (max + min) / 2

	if max == min {
		return 0, 0, l
	}

	d := max - min
	if l > 0.5 {
		s = d / (2.0 - max - min)
	} else {
		s = d / (max + min)
	}

	switch max {
	case r:
		h = (g - b) / d
		if g < b {
			h += 6
		}
	case g:
		h = (b-r)/d + 2
	case b:
		h = (r-g)/d + 4
	}
	h /= 6
	return
}

func hslToRGB(h, s, l float64) (r, g, b float64) {
	if s == 0 {
		return l, l, l
	}

	var q float64
	if l < 0.5 {
		q = l * (1 + s)
	} else {
		q = l + s - l*s
	}
	p := 2*l - q

	r = hueToRGB(p, q, h+1.0/3.0)
	g = hueToRGB(p, q, h)
	b = hueToRGB(p, q, h-1.0/3.0)
	return
}

func hueToRGB(p, q, t float64) float64 {
	if t < 0 {
		t++
	}
	if t > 1 {
		t--
	}
	if t < 1.0/6.0 {
		return p + (q-p)*6*t
	}
	if t < 1.0/2.0 {
		return q
	}
	if t < 2.0/3.0 {
		return p + (q-p)*(2.0/3.0-t)*6
	}
	return p
}
