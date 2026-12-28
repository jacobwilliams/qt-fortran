!> Bytes and devices (QByteArray, QIODevice, QFile, QBuffer), and the smaller
!> QtCore services: paths, programs, environment variables, Unix process
!> parameters, locales, QJsonValue_fromJson. Run headless with
!> QT_QPA_PLATFORM=offscreen.
module test_devices_slots

    use qt
    implicit none

contains

    !> The contents of any device from its start: takes the base class.
    function contents(dev) result(res)
        class(QIODevice), intent(in) :: dev
        character(len=:), allocatable :: res
        if (.not. dev%isSequential()) then
            if (.not. dev%seek(0)) error stop 'contents: seek failed'
        end if
        res = dev%readAll()
    end function contents

end module test_devices_slots

!> The tests.
program test_devices

    use qt
    use iso_c_binding
    use testing, only: check
    use test_devices_slots
    implicit none

    type(QApplication) :: app
    type(QTemporaryDir) :: tmp
    !> Bytes that text handling would damage: zeros, a line break, invalid UTF-8.
    character(len=*), parameter :: raw = 'a'//achar(0)//achar(10)//achar(13)//achar(200)//achar(255)//'z '

    app = QApplication()
    tmp = QTemporaryDir()
    call check(tmp%isValid(), 'temporary directory')
    call test_byte_array()
    call test_file()
    call test_descriptor()
    call test_buffer()
    call test_paths()
    call test_environment()
    call test_unix_parameters()
    call test_locale()
    call test_json_value()
    call tmp%delete()
    write(*, '(A)') 'test_devices: all checks passed'

contains

    !> QByteArray: copies, and memory used in place.
    subroutine test_byte_array()
        type(QByteArray) :: b
        real(c_double), target :: values(3)
        real(c_double), pointer :: view(:)

        b = QByteArray(raw)
        call check(b%size() == len(raw) .and. b%toString() == raw, 'QByteArray keeps every byte')
        call b%delete()
        call check(.not. c_associated(b%ptr), 'QByteArray delete')
        b = QByteArray()
        call check(b%isEmpty() .and. b%size() == 0 .and. len(b%toString()) == 0, 'empty QByteArray')
        call b%delete()

        values = [1.5_c_double, 0.0_c_double, -2.0_c_double]
        b = QByteArray_fromRawData(c_loc(values), 8*size(values))
        call check(b%size() == 24_c_long_long, 'fromRawData: size')
        call check(c_associated(b%constData(), c_loc(values)), 'fromRawData: the same memory, no copy')
        call c_f_pointer(b%constData(), view, [b%size()/8])
        call check(size(view) == 3 .and. all(view == values), 'constData as a Fortran array')
        call b%delete()
        b = QByteArray_fromRawData(c_loc(values), 8_c_long_long)
        call check(b%size() == 8, 'fromRawData: a 64-bit size')
        call b%delete()
        call check(values(3) == -2.0_c_double, 'the memory stays ours')
    end subroutine test_byte_array

    !> QFile: reading, writing and seeking with byte counts.
    subroutine test_file()
        type(QFile) :: f
        character(len=:), allocatable :: path
        integer(c_long_long) :: n
        integer(c_int), target :: numbers(1000), back(1000)
        logical :: ok
        integer :: i

        path = tmp%filePath('bytes.bin')
        f = QFile(path)
        call check(f%fileName() == path .and. .not. f%exists() .and. .not. f%isOpen(), 'QFile: a new file')
        call check(.not. f%open(QIODevice_ReadOnly), 'open fails for a missing file')
        call check(len(f%errorString()) > 0, 'errorString')
        call check(f%open(QIODevice_WriteOnly), 'open for writing')
        call check(f%isOpen() .and. f%isWritable() .and. .not. f%isReadable(), 'isWritable')
        call check(.not. f%isSequential(), 'a file is not sequential')
        n = f%write(raw)
        call check(n == len(raw), 'write bytes')
        call check(f%write('12345', 3) == 3, 'write a byte count')
        call check(f%write('12345', 2_c_long_long) == 2, 'write a 64-bit byte count')
        call check(f%write('12345', 99) == 5, 'write: no more than the data')
        call check(f%flush() .and. f%handle() >= 0, 'flush, handle')
        call f%close()
        call check(f%size() == len(raw) + 10, 'size')

        call check(f%open(QIODevice_ReadOnly), 'open for reading')
        call check(f%peek(3) == raw(1:3), 'peek')
        call check(f%pos() == 0, 'peek does not move')
        call check(f%read(len(raw)) == raw, 'read: every byte')
        call check(f%pos() == len(raw) .and. .not. f%atEnd(), 'pos')
        call check(f%read(1000) == '1231212345', 'read to the end')
        call check(f%atEnd(), 'atEnd')
        call check(len(f%read(5)) == 0, 'read at the end')
        call check(f%seek(4), 'seek')
        call check(f%read(2) == raw(5:6), 'read there')
        call check(f%seek(5_c_long_long), 'seek with a 64-bit integer')
        call check(f%read(1_c_long_long) == raw(6:6), 'read with a 64-bit integer')
        call check(contents(f) == raw//'1231212345', 'a QFile passed as a QIODevice')
        call f%close()

        ! 64-bit offsets (a sparse file beyond 4 GiB: seeking past the end is allowed when writing)
        call check(f%open(QIODevice_ReadWrite), 'open for reading and writing')
        call check(f%seek(5000000000_c_long_long), 'seek beyond 4 GiB')
        call check(f%pos() == 5000000000_c_long_long, 'pos beyond 4 GiB')
        call f%close()

        ! Fortran arrays, without going through a string
        numbers = [(i*i - 500, i = 1, size(numbers))]
        call check(f%open(QIODevice_WriteOnly), 'WriteOnly empties the file')
        call check(f%size() == 0, 'emptied')
        call check(f%write(c_loc(numbers), 4*size(numbers)) == 4000, 'write from memory')
        call f%close()
        back = 0
        call check(f%open(QIODevice_ReadOnly), 'reopen')
        call check(f%read(c_loc(back), 4*size(back)) == 4000, 'read into memory')
        call check(all(back == numbers), 'the same numbers')
        call check(f%read(c_loc(back), 4) == 0, 'read into memory at the end: 0')
        call f%close()
        ok = f%open(ior(QIODevice_WriteOnly, QIODevice_Append))
        n = f%writeInts([7, 8])
        call check(ok .and. n == 8 .and. f%size() == 4008, 'append')
        call check(f%read(c_loc(back), 4) == -1, 'read from a write-only file: -1')
        call f%close()

        call check(f%remove(), 'remove')
        call check(.not. f%exists(), 'removed')
        call check(.not. f%remove(), 'remove a missing file')
        call f%delete()
        call check(f%isNull(), 'QFile delete')
    end subroutine test_file

    !> QFile on an open file descriptor, which `close` closes or not.
    subroutine test_descriptor()
        type(QFile) :: owner, f
        character(len=:), allocatable :: path

        path = tmp%filePath('fd.bin')
        owner = QFile(path)
        call check(owner%open(ior(QIODevice_ReadWrite, QIODevice_Unbuffered)), 'the descriptor''s owner')
        f = QFile()
        call check(f%open(owner%handle(), ior(QIODevice_WriteOnly, QIODevice_Unbuffered), QFileDevice_DontCloseHandle), &
                   'open a descriptor')
        call check(f%handle() == owner%handle(), 'the same descriptor')
        call check(f%write(raw) == len(raw), 'write to it')
        call f%close()
        call check(owner%write('!') == 1, 'DontCloseHandle: still open')
        call check(contents(owner) == raw//'!', 'both writes arrived, one after the other')
        call f%delete()

        ! the default leaves it open too; AutoCloseHandle closes it
        f = QFile()
        call check(f%open(owner%handle(), QIODevice_WriteOnly), 'handleFlags is optional')
        call f%close()
        call check(owner%write('!') == 1, 'default: still open')
        if (.not. QWinEventNotifier_isSupported()) then
            ! (not on Windows, where the C runtime stops a program that uses a closed descriptor, as `owner` then does)
            call check(f%open(owner%handle(), ior(QIODevice_WriteOnly, QIODevice_Unbuffered), &
                              QFileDevice_AutoCloseHandle), 'open with AutoCloseHandle')
            call f%close()
            call check(owner%write('!') == -1, 'AutoCloseHandle: closed')
        end if
        call f%delete()
        call owner%delete()
    end subroutine test_descriptor

    !> QBuffer: a device in memory.
    subroutine test_buffer()
        type(QBuffer) :: b
        type(QByteArray) :: bytes
        real(c_double), target :: values(4)
        real(c_double) :: x

        b = QBuffer()
        call check(b%open(QIODevice_ReadWrite), 'QBuffer open')
        call check(b%write(raw) == len(raw), 'QBuffer write')
        call check(b%data() == raw, 'QBuffer data')
        call check(b%seek(1), 'QBuffer seek')
        call check(b%write('B') == 1, 'overwrite')
        call check(contents(b) == 'aB'//raw(3:), 'QBuffer readAll')
        call check(.not. b%isSequential() .and. b%atEnd() .and. b%bytesAvailable() == 0, 'at the end')
        call b%close()
        call b%setData('line 1'//achar(13)//achar(10)//'line 2')
        call check(b%open(QIODevice_ReadOnly), 'reopen')
        call check(b%size() == 14 .and. b%canReadLine(), 'setData')
        call check(b%readLine() == 'line 1', 'readLine')
        call check(b%readLine() == 'line 2', 'the last line')
        call check(b%write('x') == -1, 'read only: write fails')
        call b%delete()

        b = QBuffer(raw)
        bytes = b%buffer()
        call check(bytes%toString() == raw, 'QBuffer(data), buffer')
        call b%delete()
        call check(bytes%toString() == raw, 'the byte array outlives the buffer')
        call bytes%delete()

        ! a Fortran array read through a device, in place
        values = [1.0_c_double, 2.0_c_double, 3.0_c_double, 4.0_c_double]
        bytes = QByteArray_fromRawData(c_loc(values), 32)
        b = QBuffer(bytes)
        call check(b%open(QIODevice_ReadOnly), 'QBuffer on a Fortran array')
        call check(b%seek(16), 'seek in it')
        x = transfer(b%read(8), x)
        call check(x == 3.0_c_double, 'its bytes')
        call b%delete()
        b = QBuffer()
        call check(b%open(QIODevice_WriteOnly), 'an empty buffer')
        call check(b%write(bytes) == 32, 'write a QByteArray')
        call check(all(transfer(b%data(), values) == values), 'and back')
        call b%delete()
        call bytes%delete()
    end subroutine test_buffer

    !> QFileInfo_*, QDir_*, QStandardPaths_findExecutable.
    subroutine test_paths()
        type(QFile) :: f
        character(len=:), allocatable :: dir, exe, found

        dir = tmp%path()
        f = QFile(tmp%filePath('plain.txt'))
        call check(f%open(QIODevice_WriteOnly), 'create a file')
        call f%close()
        call check(QFileInfo_isFile(dir//'/plain.txt'), 'isFile')
        call check(.not. QFileInfo_isFile(dir) .and. .not. QFileInfo_isFile(dir//'/none'), 'isFile: directory, missing')
        call check(QDir_mkpath(dir//'/sub'), 'mkpath')
        found = QFileInfo_canonicalFilePath(dir//'/sub/.././plain.txt')
        call check(found == QFileInfo_canonicalFilePath(dir//'/plain.txt') .and. index(found, '..') == 0 .and. &
                   len(found) > 0, 'canonicalFilePath')
        call check(QFileInfo_canonicalFilePath(dir//'/none') == '', 'canonicalFilePath of a missing file')
        call f%delete()

        call check(QDir_fromNativeSeparators(QDir_toNativeSeparators('a/b/c')) == 'a/b/c', 'native separators')
        if (QWinEventNotifier_isSupported()) then
            call check(QDir_fromNativeSeparators('a\b\c') == 'a/b/c', 'fromNativeSeparators (Windows)')
        else
            call check(QDir_fromNativeSeparators('a\b\c') == 'a\b\c', 'fromNativeSeparators: unchanged')
        end if

        ! this program, found in its own directory only
        exe = QCoreApplication_applicationFilePath()
        exe = exe(index(exe, '/', back=.true.) + 1:)
        dir = QCoreApplication_applicationDirPath()
        found = QStandardPaths_findExecutable(exe, [dir])
        call check(len(found) > 0, 'findExecutable in a directory: '//found)
        call check(QStandardPaths_findExecutable(exe, [tmp%path()]) == '', 'findExecutable: not in another directory')
        call check(QStandardPaths_findExecutable('no-such-program-xyz') == '', 'findExecutable on the PATH: none')
        if (.not. QWinEventNotifier_isSupported()) &
            call check(len(QStandardPaths_findExecutable('sh')) > 0, 'findExecutable on the PATH: sh')
    end subroutine test_paths

    !> qputenv and qunsetenv.
    subroutine test_environment()
        type(QProcessEnvironment) :: env
        call check(qputenv('QTF_TEST_VARIABLE', 'some value'), 'qputenv')
        env = QProcessEnvironment_systemEnvironment()
        call check(env%value('QTF_TEST_VARIABLE') == 'some value', 'qputenv: programs started later get it')
        call env%delete()
        call check(qunsetenv('QTF_TEST_VARIABLE'), 'qunsetenv')
        env = QProcessEnvironment_systemEnvironment()
        call check(.not. env%contains('QTF_TEST_VARIABLE'), 'qunsetenv: gone')
        call env%delete()
    end subroutine test_environment

    !> QProcess%setUnixProcessParameters: a child in a session of its own leads
    !> its process group, an ordinary child is in ours.
    subroutine test_unix_parameters()
        type(QProcess) :: p
        integer :: flags

        p = QProcess()
        flags = ior(QProcess_UnixProcessFlag_CreateNewSession, QProcess_UnixProcessFlag_ResetSignalHandlers)
        call p%setUnixProcessParameters(flags)
        if (QWinEventNotifier_isSupported()) then
            call check(p%unixProcessFlags() == 0, 'setUnixProcessParameters does nothing on Windows')
        else
            call check(p%unixProcessFlags() == flags, 'setUnixProcessParameters')
            if (len(QStandardPaths_findExecutable('ps')) > 0) then
                call check(leads_group(p), 'CreateNewSession: the child leads its own process group')
                call p%setUnixProcessParameters(0)
                call check(.not. leads_group(p), 'without it, it does not')
            end if
        end if
        call p%delete()
    end subroutine test_unix_parameters

    !> Run a shell in `p`: is its process id also its process group id?
    logical function leads_group(p)
        type(QProcess), intent(in) :: p
        integer(c_long_long) :: pid, group
        character(len=:), allocatable :: line
        integer :: ierr
        call p%start('sh', [character(len=32) :: '-c', 'echo $$; ps -o pgid= -p $$'])
        call check(p%waitForFinished(), 'sh ran')
        line = p%readLine()
        read(line, *, iostat=ierr) pid
        call check(ierr == 0, 'process id')
        line = p%readLine()
        read(line, *, iostat=ierr) group
        call check(ierr == 0, 'process group id')
        leads_group = pid == group
    end function leads_group

    !> QLocale.
    subroutine test_locale()
        type(QLocale) :: c, de, ar, def
        real(c_double) :: x
        logical :: ok
        c = QLocale_c()
        call check(c%name() == 'C' .and. c%decimalPoint() == '.' .and. c%zeroDigit() == '0', 'the C locale')
        de = QLocale('de_DE')
        call check(de%name() == 'de_DE' .and. de%decimalPoint() == ',' .and. de%groupSeparator() == '.', 'de_DE')
        call check(de%toString(1234.5_c_double, 'f', 2) == '1.234,50', 'toString')
        x = de%toDouble('2,5', ok)
        call check(x == 2.5_c_double .and. ok, 'toDouble')
        x = c%toDouble('2,5x', ok)
        call check(x == 0.0_c_double .and. .not. ok, 'toDouble: not a number')
        ar = QLocale('ar_EG')
        call check(ar%zeroDigit() == char(217)//char(160), 'zeroDigit: Arabic-Indic (UTF-8)')
        def = QLocale()
        call check(len(def%decimalPoint()) > 0, 'the default locale')
        call c%delete()
        call de%delete()
        call ar%delete()
        call def%delete()
    end subroutine test_locale

    !> QJsonValue_fromJson: any kind of value, and what is wrong with bad text.
    subroutine test_json_value()
        type(QJsonValue) :: v
        type(QJsonParseError) :: e
        type(QJsonObject) :: obj

        v = QJsonValue_fromJson('42.5', e)
        call check(v%isDouble() .and. v%toDouble() == 42.5_c_double, 'fromJson: a number')
        call check(e%error == QJsonParseError_NoError .and. e%offset == -1 .and. e%errorString() == '', 'no error')
        call v%delete()
        v = QJsonValue_fromJson(' "text" ')
        call check(v%isString() .and. v%toString() == 'text', 'fromJson: a string')
        call v%delete()
        v = QJsonValue_fromJson('null', e)
        call check(v%isNull() .and. e%error == QJsonParseError_NoError, 'fromJson: null is not an error')
        call v%delete()
        v = QJsonValue_fromJson('{"a": [1, true]}')
        obj = v%toObject()
        call check(v%isObject() .and. obj%contains('a'), 'fromJson: an object')
        call obj%delete()
        call v%delete()

        v = QJsonValue_fromJson('{"a": tru}', e)
        call check(v%isUndefined() .and. e%error /= QJsonParseError_NoError, 'fromJson: bad text')
        call check(e%offset >= 6 .and. e%offset <= 10 .and. len(e%errorString()) > 0, 'the error: '//e%errorString())
        call v%delete()
        v = QJsonValue_fromJson('1 2', e)
        call check(v%isUndefined() .and. e%error /= QJsonParseError_NoError, 'fromJson: two values')
        call v%delete()
        v = QJsonValue_fromJson('', e)
        call check(v%isUndefined() .and. e%error /= QJsonParseError_NoError, 'fromJson: no text')
        call v%delete()
    end subroutine test_json_value

end program test_devices
