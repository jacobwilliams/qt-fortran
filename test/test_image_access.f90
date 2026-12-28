!> Images as memory: pixels as Fortran arrays, images on Fortran arrays,
!> formats, encoding to and decoding from memory (QImage%save, QImageReader);
!> also Markdown options and system window moves. Run headless with
!> QT_QPA_PLATFORM=offscreen.
program test_image_access

    use qt
    use iso_c_binding
    use testing, only: check
    implicit none

    type(QApplication) :: app

    app = QApplication()
    call test_pixels()
    call test_external_buffer()
    call test_formats()
    call test_encode_decode()
    call test_reader_errors()
    call test_markdown()
    call test_window()
    write(*, '(A)') 'test_image_access: all checks passed'

contains

    !> A 32-bit pixel from its hexadecimal digits (0xAARRGGBB).
    integer(c_int32_t) function argb(hex)
        character(len=8), intent(in) :: hex
        read(hex, '(Z8)') argb
    end function argb

    !> Direct access to an image's own pixels.
    subroutine test_pixels()
        type(QImage) :: img, other, same
        integer(c_int32_t), pointer :: p(:, :), q(:, :)
        integer(c_int8_t), pointer :: b(:, :)

        img = QImage(5, 3, QImage_Format_ARGB32)
        call check(img%format() == QImage_Format_ARGB32 .and. img%depth() == 32, 'QImage with a format')
        call img%fill(QColor(255, 0, 0))
        call check(img%bytesPerLine() == 20 .and. img%sizeInBytes() == 60, 'bytesPerLine, sizeInBytes')
        call check(c_associated(img%bits(), img%constBits()), 'bits and constBits: the same memory')
        call img%pixels(p)
        call check(associated(p) .and. all(shape(p) == [5, 3]), 'pixels: the shape')
        call check(all(p == argb('FFFF0000')), 'pixels: the values')
        p(5, 2) = argb('FF00FF00')
        call check(img%pixelColor(4, 1) == QColor(0, 255, 0) .and. img%pixelColor(3, 1) == QColor(255, 0, 0), &
                   'writing a pixel through the array')
        call img%pixels(b)
        call check(all(shape(b) == [20, 3]), 'pixels as bytes')

        ! implicitly shared copies: writing must not change the other image
        same = img%convertToFormat(QImage_Format_ARGB32)
        call check(c_associated(same%constBits(), img%constBits()), 'the same format: shared memory')
        call same%pixels(q)
        call check(.not. c_associated(same%constBits(), img%constBits()), 'pixels: memory of its own')
        q = argb('FF0000FF')
        call check(img%pixelColor(0, 0) == QColor(255, 0, 0), 'the other image is unchanged')
        other = img%copy()
        call check(.not. c_associated(other%constBits(), img%constBits()), 'copy: its own pixels')
        call same%delete()
        call other%delete()
        call img%delete()

        ! padded rows, and depths other than 32
        img = QImage(5, 3, QImage_Format_Grayscale8)
        call check(img%bytesPerLine() == 8, 'rows padded to 4 bytes')
        call img%pixels(p)
        call check(.not. associated(p), 'no 32-bit pixels in an 8-bit image')
        call img%pixels(b)
        b = 0_c_int8_t
        b(5, 3) = 100_c_int8_t
        call check(img%pixelColor(4, 2) == QColor(100, 100, 100), 'an 8-bit pixel')
        call img%delete()
        img = QImage('no-such-file.png')
        call img%pixels(p)
        call check(img%isNull() .and. .not. associated(p) .and. img%format() == QImage_Format_Invalid, 'a null image')
        call img%delete()
    end subroutine test_pixels

    !> Images whose memory is a Fortran array.
    subroutine test_external_buffer()
        integer(c_int32_t), target :: buffer(6, 4)    ! 4 pixels per row, and 2 unused
        type(QImage) :: img, own
        type(QPainter) :: painter

        buffer = argb('FF102030')
        img = QImage(c_loc(buffer), 4, 4, 24, QImage_Format_RGB32)
        call check(img%width() == 4 .and. img%bytesPerLine() == 24, 'QImage on a Fortran array: the layout')
        call check(c_associated(img%constBits(), c_loc(buffer)), 'the same memory')
        call check(img%pixelColor(3, 3) == QColor(16, 32, 48), 'its pixels')
        buffer(2, 3) = argb('FFFFFFFF')
        call check(img%pixelColor(1, 2) == QColor(255, 255, 255), 'changing the array changes the image')
        painter = QPainter(img)
        call painter%fillRect(0, 0, 4, 1, QColor(1, 2, 3))
        call painter%end()
        call check(all(buffer(1:4, 1) == argb('FF010203')) .and. all(buffer(5:6, 1) == argb('FF102030')), &
                   'painting changes the array (not the padding)')
        own = img%copy()
        buffer = 0
        call check(own%pixelColor(0, 0) == QColor(1, 2, 3), 'copy is independent')
        call own%delete()
        call img%delete()
        img = QImage(c_loc(buffer), 4, 4, 3, QImage_Format_RGB32)
        call check(img%isNull(), 'an impossible stride: a null image')
        call img%delete()
    end subroutine test_external_buffer

    !> convertToFormat and hasAlphaChannel.
    subroutine test_formats()
        type(QImage) :: img, rgb, pre
        integer(c_int32_t), pointer :: p(:, :)

        img = QImage(2, 2, QImage_Format_ARGB32)
        call img%fill(QColor(200, 100, 50, 128))
        rgb = img%convertToFormat(QImage_Format_RGB32)
        call check(img%hasAlphaChannel() .and. .not. rgb%hasAlphaChannel(), 'hasAlphaChannel')
        call check(rgb%format() == QImage_Format_RGB32, 'convertToFormat RGB32')
        pre = img%convertToFormat(QImage_Format_ARGB32_Premultiplied)
        call pre%pixels(p)
        call check(iand(ishft(p(1, 1), -16), 255) == 100, 'ARGB32_Premultiplied: red times alpha')
        call img%delete()
        call rgb%delete()
        call pre%delete()
        img = QImage(2, 2)
        call check(img%format() == QImage_Format_ARGB32_Premultiplied, 'the default format')
        call img%delete()
    end subroutine test_formats

    !> An image to PNG bytes and back, all in memory.
    subroutine test_encode_decode()
        type(QImage) :: img, back
        type(QBuffer) :: buffer
        type(QImageReader) :: reader
        type(QSize) :: s
        type(QTemporaryDir) :: tmp
        type(QFile) :: file
        character(len=:), allocatable :: png

        img = QImage(7, 3, QImage_Format_ARGB32)
        call img%fill(QColor(10, 20, 30))
        call img%setPixelColor(6, 2, QColor(255, 128, 0))
        buffer = QBuffer()
        call check(buffer%open(QIODevice_WriteOnly), 'buffer')
        call check(img%save(buffer, 'PNG', 90), 'save to a device')
        png = buffer%data()
        call check(png(1:4) == char(137)//'PNG', 'PNG bytes')
        call check(.not. img%save(buffer, 'NOSUCHFORMAT'), 'save: an unknown format')
        call buffer%delete()

        buffer = QBuffer(png)
        call check(buffer%open(QIODevice_ReadOnly), 'the bytes as a device')
        reader = QImageReader(buffer)
        call check(reader%canRead() .and. reader%format() == 'png', 'QImageReader recognizes the format')
        s = reader%size()
        call check(s%width == 7 .and. s%height == 3, 'size before reading')
        call reader%setAutoTransform(.true.)
        call check(reader%autoTransform() .and. reader%autoDetectImageFormat(), 'options')
        back = reader%read()
        call check(.not. back%isNull() .and. back%width() == 7, 'read')
        call check(back%pixelColor(6, 2) == QColor(255, 128, 0), 'the same picture')
        call back%delete()
        call reader%delete()

        ! scaled while reading
        call check(buffer%seek(0), 'rewind')
        reader = QImageReader(buffer, 'PNG')
        call reader%setScaledSize(QSize(14, 6))
        back = reader%read()
        call check(back%width() == 14 .and. back%height() == 6, 'setScaledSize')
        call back%delete()
        call reader%delete()
        call buffer%delete()

        ! files: by name and as a device
        tmp = QTemporaryDir()
        call check(img%save(tmp%filePath('image.dat'), 'PNG'), 'save to a file in a given format')
        reader = QImageReader(tmp%filePath('image.dat'))
        call reader%setAutoDetectImageFormat(.true.)
        back = reader%read()
        call check(back%width() == 7, 'QImageReader on a file name')
        call back%delete()
        call reader%delete()
        file = QFile(tmp%filePath('image.dat'))
        call check(file%open(QIODevice_ReadOnly), 'the file as a device')
        reader = QImageReader(file)
        back = reader%read()
        call check(back%height() == 3, 'QImageReader on a QFile')
        call back%delete()
        call reader%delete()
        call file%delete()
        call img%delete()
        call tmp%delete()
    end subroutine test_encode_decode

    !> What QImageReader says about bad input.
    subroutine test_reader_errors()
        type(QBuffer) :: buffer
        type(QImageReader) :: reader
        type(QImage) :: img

        reader = QImageReader('no-such-file.png')
        img = reader%read()
        call check(img%isNull() .and. reader%error() == QImageReader_FileNotFoundError, 'a missing file')
        call check(len(reader%errorString()) > 0, 'errorString: '//reader%errorString())
        call img%delete()
        call reader%delete()

        buffer = QBuffer('this is not an image')
        call check(buffer%open(QIODevice_ReadOnly), 'not an image')
        reader = QImageReader(buffer)
        call check(.not. reader%canRead(), 'canRead')
        img = reader%read()
        call check(img%isNull() .and. reader%error() == QImageReader_UnsupportedFormatError, 'an unknown format')
        call img%delete()
        call reader%delete()
        call buffer%delete()
    end subroutine test_reader_errors

    !> QTextDocument%setMarkdown and its features.
    subroutine test_markdown()
        type(QTextDocument) :: doc, editor_doc
        type(QTextEdit) :: edit
        character(len=*), parameter :: text = 'A **bold** <b>tag</b>'
        character(len=:), allocatable :: markdown

        doc = QTextDocument()
        call doc%setMarkdown(text)
        call check(doc%toPlainText() == 'A bold tag', 'setMarkdown: HTML is used')
        call doc%setMarkdown(text, ior(QTextDocument_MarkdownDialectGitHub, QTextDocument_MarkdownNoHTML))
        call check(doc%toPlainText() == 'A bold <b>tag</b>', 'MarkdownNoHTML: HTML is text')
        call check(index(doc%toHtml(), 'font-weight') > 0, 'Markdown still works')
        call doc%setMarkdown('~~gone~~', QTextDocument_MarkdownDialectCommonMark)
        call check(doc%toPlainText() == '~~gone~~', 'CommonMark has no strikethrough')
        call doc%setMarkdown('~~gone~~')
        call check(doc%toPlainText() == 'gone', 'GitHub does')
        ! (a heading and a list: Qt writes ** only if the font it finds is bold, and CI machines may have no fonts)
        call doc%setMarkdown('# Title'//new_line('a')//new_line('a')//'- one'//new_line('a')//'- two')
        markdown = doc%toMarkdown()
        call check(index(markdown, '# ') == 1 .and. index(markdown, new_line('a')//'- ') > 0, 'toMarkdown')
        call doc%delete()

        edit = QTextEdit()
        editor_doc = edit%document()
        call editor_doc%setMarkdown(text, QTextDocument_MarkdownNoHTML)
        call check(edit%toPlainText() == 'A bold <b>tag</b>', 'in a QTextEdit, through document()')
        call edit%delete()
    end subroutine test_markdown

    !> System moves and resizes: the offscreen platform doesn't have them, so
    !> this checks only that the calls say so.
    subroutine test_window()
        type(QWindow) :: w
        w = QWindow()
        call w%create()
        call check(.not. w%startSystemMove(), 'startSystemMove: not on this platform')
        call check(.not. w%startSystemResize(ior(Qt_BottomEdge, Qt_RightEdge)), 'startSystemResize: not on this platform')
        call w%delete()
    end subroutine test_window

end program test_image_access
