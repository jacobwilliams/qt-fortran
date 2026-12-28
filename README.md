# qt-fortran

**A Modern Fortran interface to [Qt 6](https://www.qt.io/).** Build desktop GUI
applications (windows, widgets, menus, dialogs and custom painting) entirely
in Fortran.

qt-fortran does for Fortran what [PySide6](https://doc.qt.io/qtforpython-6/)
does for Python. It wraps the Qt C++ API in a native, object-oriented Fortran
API, using only standard C interoperability (`iso_c_binding`). There are no
compiler extensions, and you never write C++.

![Function Explorer example](media/explorer.png)

*The [Function Explorer](example/explorer.f90) example, written in about 1350 lines of Fortran.*

> **Status: early development.** The API covers QtCore, QtGui, QtWidgets, QtSvg, QtNetwork
> and modern OpenGL essentials and is tested on Linux, macOS and Windows, but it may still change.

## A taste

```fortran
module hello_slots
    use qt
    implicit none
contains
    subroutine on_click(data)
        class(*), intent(inout), optional :: data
        select type (data)
        type is (QLabel)
            call data%setText('Hello from Fortran!')
        end select
    end subroutine on_click
end module hello_slots

program hello
    use qt
    use hello_slots
    implicit none
    type(QApplication) :: app
    type(QWidget) :: window
    type(QVBoxLayout) :: layout
    type(QLabel), target :: label
    type(QPushButton) :: button

    app = QApplication()
    window = QWidget()
    call window%setWindowTitle('qt-fortran')
    layout = QVBoxLayout(window)
    label = QLabel('Click the button')
    button = QPushButton('Greet')
    call layout%addWidget(label)
    call layout%addWidget(button)

    call button%clicked%connect(on_click, label)   ! signal -> Fortran slot

    call window%show()
    stop app%exec()
end program hello
```

If you know Qt or PySide, this should look familiar. The class and method names
are Qt's, so the [Qt documentation](https://doc.qt.io/qt-6/) applies directly.

## Features

- **Qt-style object API**: derived types follow the Qt class hierarchy
  (`QObject` → `QWidget` → `QAbstractButton` → `QPushButton`), with constructors
  named after the class (`QLabel('text', parent)`) and type-bound methods
  (`label%setText(...)`).
- **Signals and slots**: signals are components of the object, as in PySide:
  `call timer%timeout%connect(on_tick, state)`.
  - Slots are ordinary Fortran procedures. They receive the signal's arguments
    (none, logical, integer, real, string, or an event) and any user data you
    attach, as `class(*)`.
  - Connections are released automatically when Qt destroys the sender, or
    explicitly with `disconnect`.
  - Your own Fortran types can define and emit signals too.
- **Custom widgets**: `QtfWidget` delivers `paintEvent`, mouse, wheel, keyboard
  and resize events to Fortran slots, so you can draw anything with `QPainter`.
- **3D graphics with modern OpenGL**: `QtfOpenGLWidget` delivers `initializeGL` /
  `paintGL` to Fortran slots.
  - Shader programs, buffers and vertex array objects come from Qt's helpers.
  - Vertex data comes straight from Fortran arrays.
  - `QMatrix4x4` (perspective, lookAt, rotations, ...) is implemented in pure Fortran.
- **Strings**: UTF-8 in both directions, using ordinary `character(len=*)` and
  `character(len=:), allocatable`.
- **Cross-platform**: Linux, macOS and Windows, built and tested in CI with
  gfortran on all three.
- **Generated bindings**: most of the API is generated from compact TOML specs,
  so adding a Qt method is usually a one-line change (see [Development](#development)).

### What's covered

| Area | Classes |
|------|---------|
| Core | `QObject` (with dynamic properties and `findChild`), `QTimer`, `QEvent`, `QDateTime`, `QSettings` (persistent preferences, window geometry and layout), `QThread` (run Fortran work in a worker thread), `QProcess` and `QProcessEnvironment` (run external programs: arguments, environment, working directory, standard input/output/error, exit codes, signals), `QFileSystemWatcher` (files and folders changed by other programs), `QSocketNotifier` / `QWinEventNotifier` (the event loop calls a slot when a file descriptor or Windows handle is ready, e.g. a pipe or pseudo-terminal), `QTemporaryDir`, `QDir_mkpath`/`exists`/`removeRecursively`/`entryList`/`isDir`/`fromNativeSeparators`, `QFileInfo_canonicalFilePath`/`isFile`, `QStandardPaths_findExecutable`, `QCoreApplication_applicationFilePath`/`DirPath` and standard paths (portable directory handling, which standard Fortran lacks), `QLocale` (number formats), `qputenv`/`qunsetenv` |
| Files and devices | `QIODevice` (binary-safe `read`/`write`/`seek` with byte counts and 64-bit offsets), `QFile` (by name or file descriptor), `QBuffer` (a device in memory), `QSaveFile` (all-or-nothing file writes), `QByteArray` (also on a Fortran array, without a copy); `QProcess` and `QNetworkReply` are devices too |
| JSON | `QJsonDocument` (parse with error position, write indented or compact), `QJsonObject`, `QJsonArray` (whole Fortran arrays in and out), `QJsonValue` (`QJsonValue_fromJson` parses any single value); typed getters with fallbacks |
| Network | `QNetworkAccessManager` (GET, POST, PUT, DELETE, HEAD, custom verbs; http, https, file and data URLs), `QNetworkRequest` (headers, timeouts, redirects; `QUrl_fromLocalFile` for file URLs), `QNetworkReply` (body as bytes, status, headers, progress, errors, `waitForFinished` for scripts) |
| Application | `QApplication` (command-line arguments, organization/application names) |
| Widgets | `QWidget`, `QFrame`, `QLabel`, `QPushButton`, `QToolButton`, `QCheckBox`, `QRadioButton`, `QButtonGroup`, `QLineEdit`, `QSpinBox`, `QDoubleSpinBox`, `QSlider`, `QDial`, `QComboBox`, `QProgressBar`, `QLCDNumber`, `QDateEdit`, `QTimeEdit`, `QCalendarWidget`, `QtfWidget` (custom painting/events, size hints from Fortran) |
| Input helpers | `QDateTimeEdit`, validators (`QIntValidator`, `QDoubleValidator`, `QRegularExpressionValidator`), `QCompleter` |
| Text | `QTextEdit`, `QPlainTextEdit`, `QTextBrowser` (help pages with links); Markdown in and out of a `QTextDocument`, with or without embedded HTML |
| Code editors | `QtfPlainTextEdit` (a gutter for line numbers and markers, painting over the text, the visible lines and their geometry), `QTextDocument`, `QTextBlock`, `QTextCursor` (editing, selections, undo steps), `QtfSyntaxHighlighter` (highlighting done by Fortran, with state across lines), `QTextCharFormat`, extra selections |
| Item views | `QTableWidget`, `QListWidget`, `QTreeWidget` (an integer or string stored with each item, `findData`); `QHeaderView` (resize modes, section sizes, sort indicator, movable sections); `QTableView` with `QtfTableModel`, `QListView` with `QtfListModel` and `QTreeView` with `QtfTreeModel` (cells come from Fortran on demand, so large arrays aren't copied; with icons, check boxes, tool tips, colors, alignment and bold/italic); `QSortFilterProxyModel`, `QtfSortFilterProxyModel` (rows filtered by Fortran), `QFileSystemModel`, `QFileIconProvider`, `QtfItemDelegate` (combo / spin-box cell editors, custom-painted cells); `QModelIndex`, `QItemSelection` and `QItemSelectionModel` (select many rows in one step), widgets in cells, persistent editors |
| Containers | `QTabWidget`, `QTabBar` (standalone, with an integer per tab), `QStackedWidget`, `QStackedLayout`, `QSplitter`, `QScrollArea`, `QGroupBox`, `QDockWidget`, `QToolBox`, `QMdiArea` |
| Undo | `QUndoStack` (commands are Fortran slots), `QUndoView` |
| Layouts | `QVBoxLayout`, `QHBoxLayout`, `QGridLayout`, `QFormLayout`, `QStackedLayout`, size policies |
| Theming | `QPalette` (color roles and groups; application and widget palettes), styles (`QApplication_setStyle('Fusion')`, `QStyleFactory_keys`), light/dark color scheme |
| Scrolling | `QAbstractScrollArea` (the base of views and editors): `verticalScrollBar()`/`horizontalScrollBar()` as `QScrollBar`s, scroll-bar policies, `viewport()` |
| Main window | `QMainWindow`, `QMenuBar`, `QMenu`, `QToolBar`, `QStatusBar`, `QAction`, `QActionGroup` (one checked at a time), `QShortcut`, standard shortcuts (`QKeySequence_*`, native text), docks (split, tabify, resize, corners, tab position, custom title bars) |
| Dialogs | `QDialog`, `QDialogButtonBox`, `QMessageBox`, `QFileDialog`, `QInputDialog`, `QColorDialog`, `QFontDialog`, `QProgressDialog`, `QWizard`, `QSplashScreen` |
| Painting | `QPainter` (shapes, text, images, arcs and pies, clipping, transforms), `QPainterPath` (curves, boolean operations), `QLinearGradient`, `QRadialGradient`, `QConicalGradient`, `QTransform`, `QFontMetrics`, `QImage`, `QPixmap`, `QColor`, `QPen`, `QBrush`, `QFont` |
| SVG | `QSvgRenderer` (draw SVG files or text, scaled, one element, as images and icons), `QSvgGenerator` (paint into an SVG file, e.g. to export a plot) |
| Arrays as images | `QImage_fromArray` (a 2D Fortran array through a colormap: viridis, magma, inferno, plasma, coolwarm, gray; NaN transparent), `QImage_colorbar` |
| Image memory | `QImage` pixels as a Fortran array pointer, images on a Fortran array's memory (both without a copy), pixel formats and conversion; encoding to and decoding from files or memory (`QImage%save`, `QImageReader`) |
| Icons | `QIcon` (files, generated images or SVG), `QStyle_standardIcon`, file-type icons (`QFileIconProvider`), icons on actions, buttons, tabs, items and windows |
| Events | `QMouseEvent`, `QKeyEvent`, `QWheelEvent`, `QResizeEvent`; on any widget: `QCloseEvent` (veto closing), `QContextMenuEvent`, enter/leave, focus in/out, show/hide, drag and drop; on any object (e.g. a `QWindow`): `QtfEventFilter` (input and drag-and-drop events can be consumed) |
| Desktop | `QClipboard` (text, images, any data), `QToolTip_showText`, `QDesktopServices_openUrl` (web pages, mail, files in their default application), drag and drop (`QMimeData`, `QDropEvent`, `QDrag`; files from the desktop arrive as paths; rows and nodes dragged out of, reordered in and dropped on item views with Fortran models), cursors (per widget, override cursor), `QScreen` (size, available area, DPI, pixel ratio) |
| Geometry and math | `QPoint`, `QPointF`, `QSize`, `QSizeF`, `QRect`, `QRectF`, `QLineF`, `QMargins`, `QVector2D`, `QVector3D`, `QVector4D`, `QQuaternion` (Euler angles, slerp, look-at rotations): plain Fortran types with Qt's methods and operators, taken and returned by widget geometry (`pos`, `size`, `geometry`, `mapToGlobal`, ...), painting, paths, transforms, events, screens, shader uniforms and `QMatrix4x4` (`rotate(quaternion)`, `matrix * vector`, `QVector3D_project`/`unproject`) |
| OpenGL | `QtfOpenGLWidget`, `QOpenGLShaderProgram`, `QOpenGLBuffer`, `QOpenGLVertexArrayObject`, `QSurfaceFormat`, `QMatrix4x4`, and `glClear`, `glDrawArrays`, `glDrawElements`, ...; for external engines: `QWindow`, `QOpenGLContext`, `QWidget_createWindowContainer`; frameless windows: `QWindow%startSystemMove`/`startSystemResize` |

## Getting started

### Requirements

Everything comes from [conda-forge](https://conda-forge.org/) through
[pixi](https://pixi.sh): Qt 6 (via `pyside6`), gfortran 15, a C++ compiler,
fpm, and Python (for the build tools). Install pixi, then:

```sh
git clone https://github.com/jacobwilliams/qt-fortran.git
cd qt-fortran
pixi install
```

On **Windows**, conda-forge's Qt is built with MSVC, so the
[Visual Studio Build Tools](https://visualstudio.microsoft.com/visual-cpp-build-tools/)
must be installed. The C++ part of qt-fortran is compiled with clang in MSVC
mode. Fortran is still gfortran by default.

**Intel Fortran (ifx/ifort)** is selected with `--compiler`, as with fpm
(or by setting `FPM_FC`). Run it from a shell where the oneAPI environment is
active (`setvars.bat`, or the "Intel oneAPI command prompt"):

```sh
pixi run python tools/fpm_qt.py build --compiler ifx
pixi run python tools/fpm_qt.py test --compiler ifx
```

On Windows, the helper script links the C++ part's import library (`qtf.lib`)
and gives link.exe the library directories through the `LIB` environment
variable. No paths go on the command line, so paths with spaces
(e.g. `C:\Program Files\...`) are not a problem.

### Build, test, run

```sh
pixi run build                  # build the library and examples
pixi run test                   # run the test suite (headless)
pixi run example hello          # run an example: hello, timer, form, plot, explorer, timeseries, fieldviewer, datasets, geometry, editor, themes, surface3d, orbit3d
```

Examples:

| Example | Shows |
|---------|-------|
| [hello](example/hello.f90) | the smallest possible window |
| [timer](example/timer.f90) | `QTimer` and slots with user data |
| [form](example/form.f90) | input widgets, layouts, validation, a message box |
| [plot](example/plot.f90) | a live scrolling plot with `QtfWidget` and `QPainter` |
| [explorer](example/explorer.f90) | a tour of nearly everything: menus, toolbar, all control types, custom painting, mouse/keyboard/wheel input, animation, file and message dialogs; undo/redo of markers with a history view, a marker table with a spin-box cell editor and sorting, a searchable function-library tree, a new-plot wizard, a validated range dialog, linked help |
| [timeseries](example/timeseries.f90) | a simulation workbench: a dock of parameters (group boxes, form layouts, dial + LCD, radio group), cancellable runs in a worker thread with a progress bar, tabs with a splitter, a million-row table served from Fortran arrays (`QtfTableModel`), a statistics tree, a log console, a tool-button preset menu, input and color dialogs, a plot context menu, settings remembered between sessions, confirmation before quitting |
| [fieldviewer](example/fieldviewer.f90) | 2D fields computed in Fortran shown with `QImage_fromArray`: interference, masked peaks (NaN), Mandelbrot, and an interactive heat-diffusion solver; colormaps, colorbar, hover readout, standard icons |
| [geometry](example/geometry.f90) | the geometry and 3D math value types: drag the handles of `QLineF` segments and `QRectF` rectangles to see intersections, angles and unions; a cube painted with `QPainter` that slerps between `QQuaternion` orientations, rotates by dragging, is projected with `QMatrix4x4` and `QVector3D_project`, and picks the vertex under the mouse with `QVector3D_unproject` |
| [editor](example/editor.f90) | a Fortran code editor: syntax highlighting (strings continued across lines), a gutter with line numbers and clickable bookmarks, the current line and every occurrence of the word under the cursor highlighted, a column-80 ruler with a wavy underline past it, auto-indent, Alt+click for several cursors that type together, a find bar |
| [themes](example/themes.f90) | an application that restyles itself: light, dark, Solarized and high-contrast palettes plus an accent color, chosen from a menu action group or cycled with a shortcut; every style; pages switched by a tab bar over a stacked layout: controls (enabled and disabled), the palette's color roles, and the platform's standard shortcuts in portable and native text; on-demand tool tips; opening a web page |
| [ide](example/ide.f90) | an IDE-like window: a project tree (file icons, an index stored with each item), a file viewer that reloads when the file changes on disk, quick open with a fuzzy filter written in Fortran, an SVG logo in a dock with a custom title bar; two dock layouts (split, tabbed, resized), tabs on top, export of the dock layout as SVG |
| [surface3d](example/surface3d.f90) | an interactive 3D surface plot with modern OpenGL: GLSL shaders, an indexed mesh with lighting, orbit/zoom with the mouse, auto-rotation, PNG export |
| [datasets](example/datasets.f90) | a data catalog: datasets in a table with check boxes, color swatches and painted bar cells, a color grid (QListView), a chart of QPainterPath curves with gradient fills; drop files or text to add datasets, drag the chart out as an image, copy and paste through the clipboard |
| [orbit3d](example/orbit3d.f90) | a spacecraft orbit viewer: Kepler propagation, orbital elements and presets in a side panel, a rotating lit planet, time warp, live readouts, OpenGL 3D view |

A separate project, [demos/openframes](demos/openframes), renders an
[OpenFrames](https://github.com/ravidavi/OpenFrames) 3D scene from OpenFrames' own
render thread into a qt-fortran window. It builds OpenFrames from source in
its own pixi environment.

The `plot`, `explorer` and `editor` examples (among others) can render themselves to an image without
opening a window, which is handy on servers and in CI:

```sh
QT_QPA_PLATFORM=offscreen pixi run example explorer -- --screenshot explorer.png
```

![Live plot example](media/plot.png)

The OpenGL example needs a display with OpenGL 3.3 (the offscreen platform has
no OpenGL), but can still save a screenshot and exit:

```sh
pixi run example surface3d -- --screenshot surface.png
```

![Time series example](media/timeseries.png)

![Field viewer example](media/fieldviewer.png)

![Datasets example](media/datasets.png)

![Code editor example](media/editor.png)

![Themes example](media/themes.png)

![IDE example](media/ide.png)

![3D surface example](media/surface3d.png)

![Orbit viewer example](media/orbit3d.png)

### Using qt-fortran in your own project

qt-fortran is an ordinary [fpm](https://fpm.fortran-lang.org/) dependency. Add
it to your project's `fpm.toml`:

```toml
[dependencies]
qt-fortran = { git = "https://github.com/jacobwilliams/qt-fortran" }
```

fpm builds everything, including qt-fortran's small C++ part (the "shim" that
talks to Qt), and links Qt into your programs. Qt is C++, so fpm needs to know
three machine-specific settings, through its standard environment variables:

| Variable | Contents |
|----------|----------|
| `FPM_CXX` | the C++ compiler: `clang++` on macOS, `g++` on Linux |
| `FPM_CXXFLAGS` | `-std=c++17 -fPIC` plus Qt's include paths |
| `FPM_LDFLAGS` | Qt's library directory, and an rpath to it |

qt-fortran's helper script computes them from `pkg-config`. After fpm has
fetched the dependency (`fpm update`), run this in your project root:

```sh
eval "$(python build/dependencies/qt-fortran/tools/fpm_qt.py --env)"
fpm run
```

Instead of exporting the variables, you can let the script run fpm with them
(`python build/dependencies/qt-fortran/tools/fpm_qt.py run`). Or set the
variables yourself, e.g. on Linux:

```sh
QT="Qt6Core Qt6Gui Qt6Widgets Qt6OpenGL Qt6OpenGLWidgets Qt6Svg Qt6Network"
export FPM_CXX=g++
export FPM_CXXFLAGS="-std=c++17 -fPIC $(pkg-config --cflags $QT)"
export FPM_LDFLAGS="$(pkg-config --libs-only-L $QT) -Wl,-rpath,$(pkg-config --variable=libdir Qt6Core)"
```

The Qt libraries and the C++ runtime are declared in qt-fortran's own `fpm.toml`,
so you don't need to list them. [`ci/consumer`](ci/consumer) is a complete
minimal project; CI builds and runs it on all three platforms.

**Where Qt comes from:**
- **pixi/conda-forge (recommended):** add `qt6-main`, `gfortran`, `fpm`,
  `cxx-compiler` and `pkg-config` to your environment (see this repository's
  [pixi.toml](pixi.toml)).
- **Linux distribution packages** (Qt 6 development files, including Qt SVG
  and Qt Network, e.g. `qt6-base-dev` and `qt6-svg-dev`, and pkg-config)
  should also work.
- **Not yet supported:**
  - Homebrew's Qt on macOS, which ships only as frameworks.
  - MSYS2's MinGW Qt on Windows. It is supported by design but untested.
- **Windows with conda-forge:** Qt there is built with MSVC, which gfortran can't
  link directly. Use the helper script, which builds the C++ part as a small DLL
  (`build/qtf/qtf.dll`) and links it for you.

## Programming guide

A few conventions to know (the full list is in [plans/plan.md](plans/plan.md)):

- **Slots** are module procedures with a final optional `data` argument:

  ```fortran
  subroutine on_value(value, data)
      integer, intent(in) :: value
      class(*), intent(inout), optional :: data
      select type (data)
      type is (my_state)
          data%count = value
      end select
  end subroutine on_value
  ```

  - **Data**: the `data` passed to `connect` is stored by reference, so it needs
    the `target` attribute and must outlive the connection. Keep application
    state in one derived type and pass it to every slot.
  - **Location**: put slots in a module, not as internal procedures that use
    host variables (those need non-portable compiler trampolines).
- **Ownership** follows Qt's parent/child model.
  - Widgets with a parent, or placed in a layout, are deleted by Qt.
  - Delete top-level objects with `%delete()`.
  - Images, pixmaps, painters on images and synthetic events created from
    Fortran are also released with `delete` / `end`.
  - **Deleted objects are detected.** A handle can outlive its object, for
    example a label deleted together with its window, or a copy of a handle
    deleted through another copy. Then `isNull()` returns `.true.`, as with
    Qt's `QPointer`.
    - Calling a method on such a handle, or passing it as an argument, stops
      with a message such as `qt: QLabel%setText: the object has been deleted`.
      Without the check you would get a crash.
    - Connecting to or emitting a signal of a deleted object is caught the
      same way.
    - Deleting a handle whose object is already gone does nothing.
    - Items of table/tree widgets and non-QObject handles (images, pixmaps,
      painters) are not checked.
- **Enums** are integer constants:
  - Qt namespace values are `Qt_AlignCenter`, `Qt_Key_A`, ….
  - Class enums are `QMessageBox_Yes`, `QDialog_Accepted`, …. Combine flags with `ior`.
  - Fortran is case-insensitive, so a constant that would clash with a function
    gets its enum name too: `QMessageBox_Icon_Information`.
- **Static methods** are free procedures named `Class_method`:
  `QMessageBox_question`, `QFileDialog_getOpenFileName`, `QTimer_singleShot`,
  `QApplication_quit`.
- **Indices are 0-based** (combo box items, grid rows/columns), as in Qt.
- **Reals** are `real(c_double)` (i.e. real64); drawing methods accept integer
  or real coordinates.
- **Value types** (`QColor`, `QPoint`, `QRect`, `QVector3D`, `QQuaternion`,
  `QMatrix4x4`, ...) are plain Fortran types with public components, built with
  their structure constructors: `r = QRect(0, 0, 100, 50)`, then `r%width`,
  `r%center()`, `r%contains(QPoint(5, 5))`. Arithmetic uses operators
  (`p1 + p2`, `2.0_dp * v`, `q1 * q2`), and the integer types round as Qt
  does. Static functions follow the usual naming: `QVector3D_crossProduct`,
  `QQuaternion_fromAxisAndAngle`. Floating-point types compare (`==`) to within
  a relative 1e-12. Fortran doesn't allow calling a method directly on a
  constructor or function result (`QRect(0, 0, 9, 9)%center()`), so assign it to a
  variable first.
- **Arrays as images**: `img = QImage_fromArray(field, 'viridis', flipY=.true.)`
  maps `field(i, j)` to pixel (x, y). `flipY` puts j = 1 at the bottom, as in a
  plot. Draw the image scaled with `painter%drawImage(x, y, w, h, img)`, or show
  it in a label with `label%setPixmap(QPixmap_fromImage(img))`. Delete images
  and pixmaps you create.
- **Pixels as arrays**: `call img%pixels(p)` points `p` at the image's own
  memory, so nothing is copied. Use an `integer(c_int32_t)` pointer for the
  32-bit formats, where `p(x + 1, y + 1)` is one pixel (`0xAARRGGBB`), or an
  `integer(c_int8_t)` pointer for the bytes of any format. `p` is not
  associated if the format doesn't fit, and is valid until the image is
  deleted or replaced.

  The other way round, an image can use your array's memory:

  ```fortran
  integer(c_int32_t), target :: buffer(640, 480)
  img = QImage(c_loc(buffer), 640, 480, 4*640, QImage_Format_RGB32)   ! 4*640: bytes per row
  ```

  Drawing on `img` changes `buffer`, and changing `buffer` changes what `img`
  shows. The array must outlive the image; `img%copy()` is independent of it.
- **String lists** (header labels, combo and list items) are character arrays;
  trailing blanks are trimmed, e.g. `call table%setHorizontalHeaderLabels(['Name ', 'Value'])`.
  - **gfortran pitfall:** don't put a function result into a type-spec array
    constructor, as in `[character(len=40) :: 'n', itoa(n)]`. gfortran 15
    miscompiles it and corrupts the heap. Assign the elements to a fixed-length
    array first.
- **Disconnecting**: `call sig%disconnect()` removes every Fortran slot from
  a signal. To remove a single slot, keep the handle from `connect`:

  ```fortran
  type(QMetaObject_Connection) :: c
  call button%clicked%connect(on_click, state, connection=c)
  ...
  if (QObject_disconnect(c)) print *, 'disconnected'
  ```

  This works for event slots too: a disconnected `mousePressEvent` slot gives
  the event back to Qt's default handling. A slot may disconnect itself while
  it runs.
- **Signals defined in Fortran**: create one with the signal type's
  constructor, connect slots as usual, and call `emit`. The available types
  are `QSignal`, `QSignalBool`, `QSignalInt`, `QSignalDouble`, `QSignalString`
  and `QSignalInt2/3/4`. This decouples Fortran code from the user interface:
  a solver announces its progress, and the UI decides what to show.

  ```fortran
  type :: solver_t
      type(QSignalInt) :: progress
      type(QSignal) :: finished
  end type solver_t

  solver%progress = QSignalInt(window)   ! owned by window: freed with it
  call solver%progress%connect(on_progress, ui_state)
  call solver%progress%emit(50)          ! calls on_progress(50, ui_state)
  ```

  Slots run immediately, in connection order. Only signals created this way
  can be emitted. A signal without a parent lives until the program ends.
- **Long computations** freeze the window if they run in a slot. There are
  two ways to keep it responsive.
  - *Chunks*: call `QApplication_processEvents()` every so often inside the
    loop. This is simple, but the computation still runs on the GUI thread.
  - *A worker thread*: `QThread_create(work, data, parent)` runs `work(data)`
    on another thread when you call `start`.

    ```fortran
    job%progress = QSignalInt(window)            ! created on the GUI thread
    call job%progress%connect(on_progress, ui)   ! runs on the GUI thread
    worker = QThread_create(simulate, job, window)
    call worker%finished%connect(on_finished, ui)
    call worker%start()

    subroutine simulate(data)                    ! runs on the worker thread
        ...
        call job%progress%emit(percent)
        if (QThread_isInterruptionRequested()) return   ! after worker%requestInterruption()
    ```

    Rules for the worker:
    - Never touch widgets from the worker.
    - Copy its inputs into `data` before `start`.
    - Report through signals defined in Fortran: emitted from a worker, their
      slots run later on the GUI thread.
    - Read the results in the `finished` slot.
    - Don't change `data` while the thread runs.

    Deleting a running thread (for example with its parent window) asks it to
    stop and waits. A finished thread can be started again. Time Series Lab
    uses this pattern.
- **Models with Fortran data**: views ask for cells as they need them, so
  millions of rows cost nothing up front.
  - *Tables*: `QtfTableModel`. A slot receives `(row, column, request)` and
    fills `request`.
  - *Trees*: `QtfTreeModel`. Give the structure once as a parent array; the
    nodes are your own array indices:

    ```fortran
    tree = QtfTreeModel(2, window)
    call tree%dataRequested%connect(on_cell, state)   ! on_cell(node, column, request, data)
    call tree%setParents([0, 0, 1, 1, 2])             ! nodes 3, 4 under 1; node 5 under 2
    view = QTreeView()
    call view%setModel(tree)
    call view%currentNodeChanged%connect(on_select, state)
    ```

  - *Sorting*: with `view%setSortingEnabled(.true.)`, a table model's
    `sortRequested(column, order)` lets you sort your own arrays, e.g. through
    a permutation. For generic sorting and filtering, put a
    `QSortFilterProxyModel` between model and view. View rows are then the
    proxy's, so map them back with `proxy%mapToSourceRow(row)`.
  - *Lists*: `QtfListModel(rows)` is a one-column table model for a
    `QListView` (list or icon grid, `setViewMode(QListView_IconMode)`).
  - *More than text*: besides `setText`/`setNumber`, a slot can give a cell
    an icon (`request%setIcon`), a check box (`request%setChecked`; clicks
    arrive at the model's `checkChanged(row, column, checked)`), a tool tip,
    text and background colors, alignment, and bold or italic. Set them all
    every time: the model only asks again for what some cell has used.
  - *Cell editors*: `QtfItemDelegate` gives a column a combo-box editor
    (`setChoices`) or a spin-box editor (`setRange`).
  - *Custom-painted cells*: connect the delegate's `paintCell`. The slot gets
    the cell (its row, column, rectangle, state and text) and draws with
    `cell%painter()`; `cell%drawBackground()` and `cell%drawDefault()` draw
    Qt's selection background or the whole standard cell first.

    ```fortran
    subroutine paint_bar(cell, data)            ! a bar for values(row) in 0..1 (a module array)
        type(QtfPaintCell), intent(in) :: cell
        class(*), intent(inout), optional :: data
        type(QPainter) :: p
        call cell%drawBackground()
        p = cell%painter()
        call p%fillRect(cell%x(), cell%y() + 2, nint(values(cell%row() + 1) * cell%width()), &
                        cell%height() - 4, Qt_blue)
    end subroutine paint_bar
    ```
- **Drag and drop**: call `w%setAcceptDrops(.true.)` and connect
  `w%dragEnterEvent` (call `event%acceptProposedAction()` for data you can
  take) and `w%dropEvent` (read `event%text()`, `event%urls()` for dropped
  files, or `event%data(format)`). To start a drag, fill a `QMimeData` and
  call `QDrag(w)`'s `exec`. The clipboard (`QGuiApplication_clipboard()`)
  takes the same `QMimeData`.
  - *Windows* (e.g. one an external engine renders into): connect the same
    four events on a `QtfEventFilter(window)`. Inside a
    `QWidget_createWindowContainer`, some platforms send the drag to the
    container widget instead, so handle it there too.
  - *Item views*: `view%setDragDropMode(QAbstractItemView_DragDrop)` (or
    `_DragOnly`, `_DropOnly`, `_InternalMove`), and on a Fortran model
    `model%setDragEnabled(.true.)` and/or `model%setDropEnabled(.true.)`.
    A drag carries the rows' cells as text and the row (or node) numbers as
    `mime%items()`, so a drop target anywhere can tell what was dragged
    (`model%isDragSource(mime)` says from which model). `dragStarted` slots
    can add formats of their own. Drops arrive at the model's `dropped`
    slot as a `QtfModelDrop`: what came (`text`, `urls`, `items`,
    `isInternal`), and where it goes (`row`, `onItem`; for trees,
    `parentNode` and `node`). The slot updates the Fortran data, moves
    included, then the model.

    ```fortran
    subroutine on_dropped(drop, data)     ! reorder a list (InternalMove)
        type(QtfModelDrop), intent(in) :: drop
        class(*), intent(inout), optional :: data
        integer, allocatable :: rows(:)
        rows = drop%items()               ! the dragged rows (0-based)
        ! ... move them before row drop%row() in your arrays, then model%refresh()
    end subroutine on_dropped
    ```
- **Selecting many items**: collect the ranges in a `QItemSelection` and
  apply them in one step, so the view updates and signals only once. A
  `QModelIndex` names a cell; it is valid until the model changes.

  ```fortran
  sel = view%selectionModel()
  items = QItemSelection()
  do k = 1, size(rows)
      i = model%index(rows(k))
      call items%select(i, i)          ! a range: top left, bottom right
  end do
  call sel%select(items, ior(QItemSelectionModel_ClearAndSelect, QItemSelectionModel_Rows))
  call items%delete()
  ```

  For a tree with a Fortran model, `view%nodeIndex(node)` gives a node's index.
- **Spin box text**: a `textFromValue` slot of a `QDoubleSpinBox` changes how
  the value is shown. The value itself keeps the precision of `setDecimals`:

  ```fortran
  subroutine short_text(value, text, data)
      real(c_double), intent(in) :: value
      character(len=:), allocatable, intent(inout) :: text   ! comes in as Qt's own text
      class(*), intent(inout), optional :: data
      character(len=30) :: s
      write(s, '(F10.1)') value
      text = trim(adjustl(s))
  end subroutine short_text
  ```
- **Undo/redo**: a command is a text and an integer id of your choosing.
  `stack%push('Set value', id)` records it and immediately calls your
  `redoRequested(id)` slot, which performs it. `undo` calls your
  `undoRequested(id)` slot, which reverses it. Keep what each id needs (old
  and new values) in your own arrays. `stack%createUndoAction(window)` makes
  a menu action that tracks the stack.
- **Code editors**: `QtfPlainTextEdit` is a `QPlainTextEdit` with what a code
  editor needs. Its text is a `QTextDocument` of numbered blocks (lines).
  Read and edit it through `QTextCursor` copies (`editor%textCursor()`,
  changed and passed back with `setTextCursor`; delete them when done).
  - *Highlighting*: a `QtfSyntaxHighlighter(doc)` calls its `highlightBlock`
    slots for each line that needs formatting. The slot gets the line's
    text and formats parts of it with 0-based byte offsets. A construct that
    continues on the next line sets the block state:

    ```fortran
    subroutine on_highlight(text, block, data)
        character(len=*), intent(in) :: text
        type(QtfHighlightBlock), intent(in) :: block
        class(*), intent(inout), optional :: data
        integer :: k
        k = index(text, '!')
        if (k > 0) call block%setFormat(k - 1, len(text) - k + 1, &
                                        QTextCharFormat(foreground=Qt_darkGreen, italic=.true.))
    end subroutine on_highlight
    ```
  - *Gutter*: `editor%setGutterWidth(w)` makes room for `editor%gutter()`, a
    `QtfWidget` that scrolls with the text. Its `paintEvent` draws the lines
    from `firstVisibleBlockNumber()` to `lastVisibleBlockNumber()`, each at
    `blockBoundingGeometry(n)%y`.
  - *Overlays*: extra selections (`addExtraSelection(start, end, format,
    fullWidth)`) color text without changing it. `viewportPaintEvent` slots
    draw over the text after Qt has painted it.
  - *Keys and mouse*: a `QtfEventFilter` on the editor (keys) or on
    `editor%viewport()` (mouse) can take over an event with
    `event%accept()`, e.g. for auto-indent or extra cursors.
- **Themes**: build a `QPalette` (start from `QPalette()`, the current
  one), set colors by role and apply it to the whole application. The
  Fusion style follows palettes on every platform:

  ```fortran
  ok = QApplication_setStyle('Fusion')
  pal = QPalette()
  call pal%setColor(QPalette_Window, QColor(45, 45, 48))
  call pal%setColor(QPalette_WindowText, QColor(230, 230, 230))
  call pal%setColor(QPalette_Text, QColor(128, 128, 128), QPalette_Disabled)   ! one group only
  call QApplication_setPalette(pal)
  call pal%delete()
  ```

  Menus of exclusive choices use a `QActionGroup`: its `triggered` slot gets
  the index of the action. Standard shortcuts come from the platform:
  `act%setStandardShortcut(QKeySequence_Save)`.
- **External programs**: `QProcess` runs a program (found on the PATH)
  with its arguments, without a shell. In a GUI, connect its signals and
  let it run alongside the event loop:

  ```fortran
  proc = QProcess(window)
  call proc%readyReadStandardOutput%connect(on_output, state)   ! proc%readAllStandardOutput()
  call proc%finished%connect(on_finished, state)                ! (exitCode, exitStatus)
  call proc%setWorkingDirectory(project_dir)
  call proc%start('fpm', [character(len=5) :: 'build'])
  ```

  In a script or a test, wait instead: `proc%waitForFinished()`, then read
  the output. Output comes as raw bytes. `write` and `closeWriteChannel`
  feed standard input, and `setProcessEnvironment` sets the environment
  (start from `QProcessEnvironment_systemEnvironment()`).
- **Files and devices**: `QFile`, `QBuffer`, `QSaveFile`, `QProcess` and
  `QNetworkReply` share the methods of `QIODevice`. Data is raw bytes in a
  `character` string: nothing is trimmed or converted. Byte counts can be
  default or 64-bit integers; results (`write`, `pos`, `size`, ...) are
  `integer(c_long_long)`.

  ```fortran
  f = QFile('data.bin')
  if (.not. f%open(QIODevice_ReadOnly)) stop 'cannot open data.bin'
  ok = f%seek(offset)                             ! a 64-bit offset
  header = f%read(16)                             ! at most 16 bytes
  n = f%read(c_loc(x), 8*size(x))                 ! straight into an array; -1: error
  call f%delete()                                 ! closes it too
  ```

  `QBuffer(bytes)` is a device that reads from memory. An empty `QBuffer()`
  collects what is written to it, e.g. a PNG file:
  `ok = img%save(buffer, 'PNG')`, then `buffer%data()`.
- **Docks**: add dock widgets to a `QMainWindow`, then arrange them:
  `splitDockWidget(a, b, Qt_Vertical)` puts `b` below `a`,
  `tabifyDockWidget(a, b)` stacks them as tabs, and
  `resizeDocks([a, b], [300, 200], Qt_Horizontal)` sets their sizes.
  `setCorner` says which area owns each corner, `setTabPosition` where
  tabs go. Give each dock and tool bar an `objectName` and
  `saveState`/`restoreState` keep the layout between runs.
- **Item data**: store an index into your own arrays with each item
  (`item%setData(0, k)` on a tree item, `item%setData(k)` on a table item,
  `list%setItemData(row, k)`). It follows the item when the view sorts, and
  `findData(k)` finds the item again.
- **Fortran filters**: a `QtfSortFilterProxyModel` asks its
  `filterAcceptsRow` slots about each source row (after the standard
  filter), e.g. for fuzzy matching. Call `proxy%invalidateFilter()` when
  the filter's settings change:

  ```fortran
  subroutine on_filter(row, data)
      type(QtfFilterRow), intent(in) :: row
      class(*), intent(inout), optional :: data
      select type (s => data)
      type is (app_state)
          if (s%values(row%row() + 1) < s%threshold) call row%setAccepted(.false.)
      end select
  end subroutine on_filter
  ```
- **SVG**: `QSvgRenderer(source)` takes a file or SVG text; draw it with
  `r%render(painter, x, y, w, h)`, or make an icon with `r%toIcon(32, 32)`.
  To export a drawing, paint on `QPainter(QSvgGenerator(file, w, h))` and
  `end` the painter.
- **Watching files**: `QFileSystemWatcher%addPath` for a file or folder;
  `fileChanged` and `directoryChanged` arrive in the event loop. Editors
  often save by replacing the file, which drops it from the watch list, so
  add it again in the slot.
- **Dates and times**: `QDateTime` is a value type with fields `year` …
  `msec`, in local time.

  ```fortran
  t = QDateTime_currentDateTime()
  print *, t%toString('yyyy-MM-dd HH:mm:ss')
  deadline = t%addDays(7)
  if (t < deadline) print *, t%secsTo(deadline), ' s left'
  ```

  It also has `QDateTime_fromString` (a Qt format, or ISO 8601),
  `addSecs/addMonths/...`, epoch milliseconds, `dayOfWeek`, and comparisons.
- **Properties**: `call w%setProperty('state', 'error')` attaches a value to
  any object. Read it back with `stringProperty`, `intProperty`, … .
  - Style sheets can select on properties, e.g. `*[state="error"] { color: red }`.
    Call `w%repolish()` after changing one.
  - `call window%findChild('okButton', button)` finds a descendant by
    `objectName`.
- **External rendering engines** (e.g. OpenFrames) can draw into a Qt
  window from their own render thread.
  - *Setup*: create a plain `QWindow` with `setSurfaceType(QSurface_OpenGLSurface)`
    and embed it with `QWidget_createWindowContainer(window, parent)`. Give
    the engine make-current and swap-buffers callbacks that call
    `context%makeCurrent(window)` and `context%swapBuffers(window)` on a
    `QOpenGLContext`.
  - *Events*: `QtfEventFilter(window)` forwards the window's expose, resize,
    mouse and key events to your slots. Start the engine on the first expose.
  - *Native surface*: an engine drawing into the window's native handle
    (`winId`, e.g. Vulkan) stops and releases it in a
    `surfaceAboutToBeDestroyed` slot, sent while the surface still exists
    (`destroy`, re-parenting, the window deleted); `surfaceCreated` says it
    exists again.
  - *Threads*: on Windows and Linux the context can be created and used on
    the render thread. macOS (`QOpenGLContext_supportsThreadedOpenGL()` is
    false) needs AppKit's updates on the main thread:
    - set `Qt_AA_DontCheckOpenGLContextThreadAffinity`;
    - create the context on the GUI thread;
    - call `makeCurrent` from the render thread as usual. It has the GUI
      thread make the context current first, which applies any update the
      window needs (after a move, resize or screen change), and waits for
      that. So don't block the GUI thread waiting for the render thread while
      it renders: after 2 s, `makeCurrent` gives up and returns false;
    - release the context after every frame.
  - [test/test_render_thread.f90](test/test_render_thread.f90) is a complete,
    engine-free example of both paths.
- **Closing and settings**: every widget has `closeEvent` and `contextMenuEvent`
  signals. A close slot can keep the window open:

  ```fortran
  subroutine on_close(event, data)
      type(QCloseEvent), intent(in) :: event
      class(*), intent(inout), optional :: data
      if (QMessageBox_question('Quit', 'Discard changes?') /= QMessageBox_Yes) then
          call event%ignore()      ! stay open
      else
          call save_settings()
      end if
  end subroutine on_close
  ```

  Connect it with `call window%closeEvent%connect(on_close, state)`. Route a
  Quit action through `window%close()` rather than `QApplication_quit()`, so
  the slot runs.

  For `QSettings`, set `QApplication_setOrganizationName` and
  `QApplication_setApplicationName` first. Then use `QSettings()` for the
  platform's native store, or `QSettings('file.ini')` for an INI file.
  - Write values with the generic `setValue(key, value)`.
  - Read them with `stringValue`, `intValue`, `doubleValue` or `boolValue`,
    which take a default for missing keys.
  - Remember window layout with `setValue('geometry', window%saveGeometry())`
    and `window%restoreGeometry(...)`.
  - For docks and tool bars, use `saveState` / `restoreState`. Give each dock
    and tool bar an `objectName` first.

## How it works

```mermaid
block-beta
    columns 1
    app["Your program"]
    api["Fortran API: qt_core, qt_gui, qt_widgets, qt_opengl"]
    raw["Raw bind(C) interfaces: qt_c_* modules"]
    shim["C++ shim: src/shim"]
    qt["Qt 6: Core, Gui, Widgets, OpenGL"]
```

- **The shim** exposes Qt as flat C functions (`qtf_qlabel_setText(void*,
  const char*, int)`), with Qt objects passed as opaque pointers. fpm compiles
  it into the qt-fortran library with a C++ compiler that matches Qt's ABI.
  - On Windows with conda-forge's MSVC-built Qt, it's built as a separate DLL
    instead. Its interface is pure C, so MinGW gfortran can link it.
- **Signals** are connected in C++ with lambdas that call one Fortran
  `bind(C)` dispatcher. The dispatcher looks up the Fortran slot (a procedure
  pointer) and its user data in a registry. Qt's `moc` isn't needed.
- **Virtual functions** (e.g. `paintEvent`) are overridden by a small C++
  subclass, `QtfWidget`, which forwards each event to Fortran slots.

## Development

### Repository layout

```
spec/       binding specs (TOML): core_classes.toml, gui.toml, widgets.toml, opengl.toml
src/        Fortran sources: core/ (mostly hand-written), gui/, widgets/, opengl/ (mostly generated), qt.f90
src/shim/   C++ shim: qtf_common.h, qtf_core.cpp (hand-written); qtf_core_classes.cpp, qtf_gui.cpp,
            qtf_widgets.cpp, qtf_opengl.cpp (generated)
ci/consumer a separate fpm project that depends on qt-fortran (CI check and template)
tools/      fpm_qt.py, gen_bindings.py, gen_c_interfaces.py, check_fortran.py
test/       headless test programs (one per area)
example/    example applications
demos/      separate projects that combine qt-fortran with other libraries (demos/openframes)
plans/      plan.md: design decisions, conventions and project history;
            plan-vibefpmgui.md: side project, porting VibeFPMGUI to qt-fortran
```

### Adding to the API

Most bindings are generated. A class in `spec/widgets.toml` looks like this:

```toml
[[class]]
name = "QSpinBox"
base = "QWidget"
doc = "An integer spin box."
ctor = "(parent: QWidget?) -- Create a spin box (range 0..99)."
signals = ["valueChanged: int -- The value changed."]
methods = [
    "setRange(minimum: int, maximum: int) -- Set the allowed range.",
    "value() -> int -- The current value.",
]
```

From this, [`tools/gen_bindings.py`](tools/gen_bindings.py) generates:
- the C++ shim functions;
- the Fortran type, constructor, type-bound procedures and signal wiring.

[`tools/gen_c_interfaces.py`](tools/gen_c_interfaces.py) then generates the raw
`bind(C)` interfaces from the shim. To add an API:

1. Edit the spec. The format is documented at the top of `gen_bindings.py`. It
   covers strings, logicals, enums, object handles, optional arguments with
   defaults, static functions, integer-or-real overloads, value types, signals,
   and verbatim C++/Fortran for anything irregular.
2. Run `pixi run gen`.
3. Add a check to the tests and run `pixi run test`.

Never edit generated files (they say so at the top). `pixi run gen-check` fails
if any of them is stale.

### Checks

```sh
pixi run test        # headless tests (QT_QPA_PLATFORM=offscreen); the OpenGL test SKIPs here
pixi run test-gl     # the OpenGL test on the real display
pixi run lint        # every procedure/type documented; implicit none in interface bodies
pixi run gen-check   # generated files up to date
```

CI ([.github/workflows/ci.yml](.github/workflows/ci.yml)) builds and tests on
Ubuntu, macOS and Windows, runs `lint` and `gen-check`, and runs the OpenGL test
on macOS (the only runner with a window server).

### Code style

- Every module, procedure and type has a [FORD](https://forddocs.readthedocs.io)
  docstring (`!>` before, `!!` after).
- API docs can be generated with `ford ford.md`.
- Fortran sources are ASCII. Tests build UTF-8 strings from explicit bytes.

## Roadmap

- Smoother packaging: a conda-forge package, and Homebrew (framework) Qt support.
- More of Qt: Qt Charts / Qt Graphs (deferred for now). See the roadmap in [plans/plan.md](plans/plan.md).
- Seeding specs from PySide6's type-system XML files to cover more of the API
  faster.

See [plans/plan.md](plans/plan.md) for the design history and the reasoning behind the
decisions above.

## License

MIT. See [LICENSE](LICENSE).
