!> Model indexes and selections (QModelIndex, QItemSelection,
!> QItemSelectionModel), widgets and persistent editors in item views, the
!> text of a QDoubleSpinBox made by Fortran, and a few QWidget additions.
!> Run headless with QT_QPA_PLATFORM=offscreen.
module test_selection_slots

    use qt
    use iso_c_binding, only: c_double
    implicit none

    !> What the slots saw.
    type :: selection_log
        integer :: changes = 0
        integer :: current(4) = -9
        integer :: value_changes = 0
    end type selection_log

contains

    !> Count selection changes.
    subroutine on_selection(data)
        class(*), intent(inout), optional :: data
        select type (data)
        type is (selection_log)
            data%changes = data%changes + 1
        end select
    end subroutine on_selection

    !> Record the current item.
    subroutine on_current(a, b, c, d, data)
        integer, intent(in) :: a, b, c, d
        class(*), intent(inout), optional :: data
        select type (data)
        type is (selection_log)
            data%current = [a, b, c, d]
        end select
    end subroutine on_current

    !> Count value changes.
    subroutine on_value(value, data)
        real(c_double), intent(in) :: value
        class(*), intent(inout), optional :: data
        select type (data)
        type is (selection_log)
            data%value_changes = data%value_changes + 1
        end select
    end subroutine on_value

    !> Cell text: 'node:column' (or 'row:column').
    subroutine on_cell(row, column, request, data)
        integer, intent(in) :: row, column
        type(QtfModelRequest), intent(inout) :: request
        class(*), intent(inout), optional :: data
        character(len=20) :: s
        write(s, '(I0,":",I0)') row, column
        call request%setText(trim(s))
    end subroutine on_cell

    !> Show one decimal only, in scientific notation from 1000 on.
    subroutine one_decimal(value, text, data)
        real(c_double), intent(in) :: value
        character(len=:), allocatable, intent(inout) :: text
        class(*), intent(inout), optional :: data
        character(len=30) :: s
        if (abs(value) >= 1000) then
            write(s, '(ES10.1E2)') value
        else
            write(s, '(F10.1)') value
        end if
        text = trim(adjustl(s))
    end subroutine one_decimal

    !> Drop trailing zeros from Qt's text (the example in QDoubleSpinBox's documentation).
    subroutine short_text(value, text, data)
        real(c_double), intent(in) :: value
        character(len=:), allocatable, intent(inout) :: text
        class(*), intent(inout), optional :: data
        do while (index(text, '.') > 0 .and. scan(text(len(text):), '0.') > 0)
            text = text(:len(text) - 1)
        end do
    end subroutine short_text

end module test_selection_slots

!> The tests.
program test_selection

    use qt
    use iso_c_binding, only: c_double
    use testing, only: check
    use test_selection_slots
    implicit none

    type(QApplication) :: app

    app = QApplication()
    call test_indexes()
    call test_batch_selection()
    call test_tree_model()
    call test_tree_widget()
    call test_table_widget()
    call test_spin_box()
    call test_widget()
    write(*, '(A)') 'test_selection: all checks passed'

contains

    !> QModelIndex as a value.
    subroutine test_indexes()
        type(QTableWidget) :: table
        type(QAbstractItemModel) :: model
        type(QModelIndex) :: none, i, j

        table = QTableWidget(3, 2)
        call table%setItem(1, 1, QTableWidgetItem('cell'))
        model = table%model()
        call check(.not. model%isNull() .and. model%rowCount() == 3 .and. model%columnCount() == 2, 'view%model()')
        i = model%index(1, 1)
        call check(i%isValid() .and. i%row() == 1 .and. i%column() == 1 .and. i%data() == 'cell', 'QModelIndex')
        call check(model%data(i, Qt_EditRole) == 'cell' .and. i%data(Qt_ToolTipRole) == '', 'data in a role')
        j = model%index(9, 9)
        call check(.not. j%isValid() .and. j%row() == -1 .and. j%data() == '', 'an index out of range')
        call check(.not. none%isValid() .and. none == j .and. none /= i, 'invalid indexes')
        j = i%sibling(0, 1)
        call check(j%isValid() .and. j%row() == 0 .and. j /= i .and. j == model%index(0, 1), 'sibling, ==')
        j = i%parent()
        call check(.not. j%isValid(), 'a table cell has no parent')
        call check(model%rowCount(i) == 0, 'rowCount under a cell')
        call table%setCurrentIndex(i)
        call check(table%currentIndex() == i .and. table%currentRow() == 1, 'setCurrentIndex')
        call table%delete()
        call check(.not. i%isValid(), 'the index of a deleted model is not valid')
        model = i%model()
        call check(model%isNull(), 'and has no model')
        i = QModelIndex()
        call check(.not. i%isValid() .and. i%row() == -1 .and. i == j, 'QModelIndex(): the invalid index')
    end subroutine test_indexes

    !> Many rows of a table selected with one call.
    subroutine test_batch_selection()
        type(selection_log), target :: log
        type(QtfTableModel) :: model
        type(QTableView) :: view
        type(QItemSelectionModel) :: sel
        type(QItemSelection) :: items, copy
        type(QModelIndex), allocatable :: found(:)
        type(QModelIndex) :: a, b
        integer, parameter :: rows(4) = [2, 5, 11, 40]
        integer :: k

        model = QtfTableModel(100, 3)
        call model%dataRequested%connect(on_cell)
        view = QTableView()
        sel = view%selectionModel()
        call check(sel%isNull(), 'no model, no selection model')
        call view%setModel(model)
        sel = view%selectionModel()
        call check(.not. sel%isNull(), 'selectionModel')
        call sel%selectionChanged%connect(on_selection, log)
        call sel%currentChanged%connect(on_current, log)

        call view%selectRow(50)
        log%changes = 0
        items = QItemSelection()
        call check(items%isEmpty(), 'QItemSelection empty')
        do k = 1, size(rows)
            a = model%index(rows(k))
            call items%select(a, a)
        end do
        call check(items%count() == 4 .and. items%contains(model%index(5)) .and. &
                   .not. items%contains(model%index(6)), 'QItemSelection')
        call sel%select(items, ior(QItemSelectionModel_ClearAndSelect, QItemSelectionModel_Rows))
        call check(log%changes == 1, 'one selectionChanged for all rows')
        found = sel%selectedRows()
        call check(size(found) == 4, 'selectedRows')
        call check(all([(sel%isRowSelected(rows(k)), k = 1, size(rows))]), 'the right rows')
        call check(.not. sel%isRowSelected(50), 'ClearAndSelect: the old selection is gone')
        found = sel%selectedIndexes()
        call check(size(found) == 12, 'selectedIndexes: whole rows')
        call check(index(found(1)%data(), ':') > 0, 'their data')

        ! one index, toggling, and a range without extending it to rows
        a = model%index(5, 1)
        call sel%select(a, ior(QItemSelectionModel_Deselect, QItemSelectionModel_Rows))
        call check(.not. sel%isRowSelected(5) .and. sel%isRowSelected(2), 'select an index: Deselect, Rows')
        copy = sel%selection()
        call check(copy%contains(model%index(2, 2)), 'selection()')
        call copy%delete()
        call items%delete()
        a = model%index(0, 0)
        b = model%index(1, 1)
        items = QItemSelection(a, b)
        found = items%indexes()
        call check(size(found) == 4, 'QItemSelection(topLeft, bottomRight), indexes')
        copy = QItemSelection(b, b)
        call items%merge(copy, QItemSelectionModel_Deselect)
        call check(.not. items%contains(b) .and. items%contains(a), 'merge')
        call copy%delete()
        call sel%select(items, QItemSelectionModel_ClearAndSelect)
        call check(sel%isSelected(a) .and. .not. sel%isSelected(b), 'isSelected')
        call items%clear()
        call check(items%isEmpty(), 'clear')
        call items%delete()

        call sel%setCurrentIndex(b, QItemSelectionModel_NoUpdate)
        call check(sel%currentIndex() == b .and. all(log%current(1:2) == [1, 1]), 'setCurrentIndex, currentChanged')
        call check(sel%isSelected(a), 'NoUpdate: the selection stays')
        call sel%clearSelection()
        a = sel%currentIndex()
        call check(.not. sel%hasSelection() .and. a%isValid(), 'clearSelection')
        call sel%clear()
        a = sel%currentIndex()
        call check(.not. a%isValid(), 'clear')

        call view%selectAll()
        found = sel%selectedRows()
        call check(size(found) == 100, 'selectAll')
        call view%delete()
        call check(sel%isNull(), 'the view owned its selection model')
        call model%delete()
    end subroutine test_batch_selection

    !> Indexes and selections of tree nodes, through a proxy.
    subroutine test_tree_model()
        type(QtfTreeModel) :: model
        type(QSortFilterProxyModel) :: proxy
        type(QTreeView) :: view
        type(QItemSelectionModel) :: sel
        type(QItemSelection) :: items
        type(QModelIndex) :: i, p

        model = QtfTreeModel(2)
        call model%dataRequested%connect(on_cell)
        call model%setParents([0, 0, 1, 1, 2])
        i = model%index(0, 1, model%index(0))      ! the first child of node 1
        call check(i%isValid() .and. i%data() == '3:1', 'an index under a parent')
        p = i%parent()
        call check(p%isValid() .and. p%data() == '1:0', 'parent')
        call check(model%rowCount(p) == 2, 'rowCount under a parent')

        proxy = QSortFilterProxyModel()
        call proxy%setSourceModel(model)
        view = QTreeView()
        call view%setModel(proxy)
        call view%setSelectionMode(QAbstractItemView_ExtendedSelection)
        items = QItemSelection()
        i = view%nodeIndex(4)
        call check(i%isValid() .and. i%data() == '4:0', 'nodeIndex through a proxy')
        call items%select(i, i)
        p = view%nodeIndex(5)
        call items%select(p, p)
        sel = view%selectionModel()
        call sel%select(items, ior(QItemSelectionModel_ClearAndSelect, QItemSelectionModel_Rows))
        call check(sel%isSelected(view%nodeIndex(5)) .and. .not. sel%isSelected(view%nodeIndex(3)), &
                   'nodes with different parents selected together')
        i = view%nodeIndex(99)
        call check(.not. i%isValid(), 'nodeIndex: no such node')
        call items%delete()
        call view%delete()
        call proxy%delete()
        call model%delete()
    end subroutine test_tree_model

    !> QTreeWidget: selected items, indexes of items, widgets and editors.
    subroutine test_tree_widget()
        type(selection_log), target :: log
        type(QTreeWidget) :: tree
        type(QTreeWidgetItem) :: top, child, item
        type(QTreeWidgetItem), allocatable :: chosen(:)
        type(QModelIndex) :: i
        type(QPushButton) :: button
        type(QWidget) :: w

        tree = QTreeWidget()
        call tree%setColumnCount(2)
        call tree%setSelectionMode(QAbstractItemView_ExtendedSelection)
        top = QTreeWidgetItem(tree, [character(len=5) :: 'top', 'x'])
        child = QTreeWidgetItem(top, [character(len=5) :: 'child', 'y'])
        call tree%expandAll()
        chosen = tree%selectedItems()
        call check(size(chosen) == 0, 'selectedItems: none')
        call tree%itemSelectionChanged%connect(on_selection, log)
        call child%setSelected(.true.)
        chosen = tree%selectedItems()
        call check(log%changes == 1 .and. size(chosen) == 1, 'itemSelectionChanged, selectedItems')
        call check(chosen(1)%text(0) == 'child', 'the selected item')
        call tree%selectAll()
        chosen = tree%selectedItems()
        call check(size(chosen) == 2, 'selectAll')

        i = tree%indexFromItem(child, 1)
        call check(i%isValid() .and. i%column() == 1 .and. i%data() == 'y', 'indexFromItem')
        item = tree%itemFromIndex(i)
        call check(item%text(0) == 'child', 'itemFromIndex')
        i = i%parent()
        call check(i == tree%indexFromItem(top), 'the parent''s index')

        w = tree%indexWidget(i)
        call check(w%isNull(), 'indexWidget: none')
        button = QPushButton('in a cell')
        call button%setObjectName('cell-button')
        call tree%setIndexWidget(i, button)
        w = tree%indexWidget(i)
        call check(w%objectName() == 'cell-button', 'setIndexWidget, indexWidget')
        call tree%delete()
        call check(button%isNull(), 'the view owned the widget')
    end subroutine test_tree_widget

    !> QTableWidget: cell widgets and persistent editors.
    subroutine test_table_widget()
        type(QTableWidget) :: table
        type(QTableWidgetItem) :: item
        type(QAbstractItemModel) :: model
        type(QProgressBar) :: bar
        type(QWidget) :: w
        type(QModelIndex) :: i

        table = QTableWidget(2, 2)
        item = QTableWidgetItem('text')
        call table%setItem(0, 0, item)
        w = table%cellWidget(0, 1)
        call check(w%isNull(), 'cellWidget: none')
        bar = QProgressBar()
        call bar%setObjectName('bar')
        call table%setCellWidget(0, 1, bar)
        w = table%cellWidget(0, 1)
        call check(w%objectName() == 'bar', 'setCellWidget, cellWidget')
        call table%removeCellWidget(0, 1)
        w = table%cellWidget(0, 1)
        call check(w%isNull(), 'removeCellWidget')

        call check(.not. table%isPersistentEditorOpen(item), 'no editor yet')
        call table%openPersistentEditor(item)
        call check(table%isPersistentEditorOpen(item), 'openPersistentEditor(item)')
        call table%closePersistentEditor(item)
        call check(.not. table%isPersistentEditorOpen(item), 'closePersistentEditor(item)')
        model = table%model()
        i = model%index(1, 1)
        call table%openPersistentEditor(i)
        call check(table%isPersistentEditorOpen(i), 'openPersistentEditor(index)')
        call table%closePersistentEditor(i)
        call check(.not. table%isPersistentEditorOpen(i), 'closePersistentEditor(index)')
        call table%delete()
    end subroutine test_table_widget

    !> QDoubleSpinBox%textFromValue: other text, the same value.
    subroutine test_spin_box()
        type(selection_log), target :: log
        type(QDoubleSpinBox) :: spin
        type(QLineEdit) :: edit
        type(QLocale) :: c, de
        type(QMetaObject_Connection) :: connection

        spin = QDoubleSpinBox()
        c = QLocale_c()
        call spin%setLocale(c)
        call spin%setDecimals(4)
        call spin%setRange(-1.0e6_c_double, 1.0e6_c_double)
        call spin%setSuffix(' m')
        call spin%setValue(1.2345_c_double)
        call check(spin%cleanText() == '1.2345', 'Qt''s text')
        call spin%valueChanged%connect(on_value, log)
        call spin%textFromValue%connect(one_decimal, connection=connection)
        call check(spin%cleanText() == '1.2', 'textFromValue: shown at once')
        call check(spin%value() == 1.2345_c_double .and. log%value_changes == 0, 'the value is the same')
        call spin%interpretText()
        call check(spin%value() == 1.2345_c_double, 'interpreting unchanged text keeps the precision')
        call spin%setValue(2.71828_c_double)
        call check(spin%value() == 2.7183_c_double .and. spin%cleanText() == '2.7', 'rounded to `decimals`, not to the text')
        call spin%setValue(12345.678_c_double)
        call check(spin%cleanText() == '1.2E+04', 'scientific notation')
        call spin%interpretText()
        call check(spin%value() == 12345.678_c_double, 'kept there too')

        ! what the user types
        call spin%findChild('qt_spinbox_lineedit', edit)
        call check(.not. edit%isNull(), 'the editor')
        call edit%setText('3.25 m')
        call check(spin%value() == 3.25_c_double, 'typing a number')
        call edit%setText('-2.5e2 m')
        call check(spin%value() == -250.0_c_double, 'typing scientific notation')
        call edit%setText('nonsense m')
        call spin%interpretText()
        call check(spin%value() == -250.0_c_double .and. spin%cleanText() == '-250.0', 'nonsense: back to the value')
        call edit%setText('1e9 m')
        call spin%interpretText()
        call check(spin%value() == -250.0_c_double, 'out of range: back to the value')
        call edit%setText('0.123456 m')
        call check(spin%value() == 0.1235_c_double, 'typed values are rounded to `decimals`')
        call check(QObject_disconnect(connection), 'disconnect')
        call spin%setValue(1.5_c_double)
        call check(spin%cleanText() == '1.5000', 'Qt''s text again')

        ! changing Qt's text
        call spin%textFromValue%connect(short_text)
        call check(spin%cleanText() == '1.5', 'trailing zeros dropped')
        call spin%setValue(20.0_c_double)
        call check(spin%cleanText() == '20', 'no decimals left')
        call spin%textFromValue%disconnect()

        ! the widget's locale, with Qt's own text
        de = QLocale('de_DE')
        call spin%setLocale(de)
        call spin%setValue(2.5_c_double)
        call check(spin%cleanText() == '2,5000', 'setLocale')
        call c%delete()
        c = spin%locale()
        call check(c%decimalPoint() == ',', 'locale')
        call spin%textFromValue%connect(one_decimal)
        call edit%setText('7,25 m')
        call check(spin%value() == 7.25_c_double, 'typing in the widget''s locale')
        call c%delete()
        call de%delete()
        call spin%delete()
    end subroutine test_spin_box

    !> windowHandle and startDragDistance.
    subroutine test_widget()
        type(QWidget) :: window
        type(QLabel) :: label
        type(QWindow) :: handle

        window = QWidget()
        label = QLabel('inside', window)
        handle = window%windowHandle()
        call check(handle%isNull(), 'windowHandle: none before the window is shown')
        call window%setWindowTitle('native')
        call window%show()
        handle = window%windowHandle()
        call check(.not. handle%isNull() .and. handle%title() == 'native', 'windowHandle')
        handle = label%windowHandle()
        call check(handle%isNull(), 'windowHandle: none for a child')
        call window%delete()
        call check(QApplication_startDragDistance() > 0, 'startDragDistance')
    end subroutine test_widget

end program test_selection
