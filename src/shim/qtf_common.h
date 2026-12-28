// Shared definitions for the qtf C ABI shim.
#pragma once

#include <QByteArray>
#include <QObject>
#include <QString>
#include <QStringList>

#include <cstdint>
#include <cstdlib>
#include <initializer_list>
#include <memory>
#include <vector>

// Every shim function is exported from the qtf shared library.
#if defined(_WIN32)
#define QTF_API extern "C" __declspec(dllexport)
#else
#define QTF_API extern "C" __attribute__((visibility("default")))
#endif

// Signal ids: must match the QTF_SIG_* parameters in src/core/qt_c_core.f90.
enum qtf_signal : int {
    // core (1..999)
    QTF_SIG_QOBJECT_DESTROYED = 1,
    QTF_SIG_QOBJECT_OBJECTNAMECHANGED = 2,
    QTF_SIG_QTIMER_TIMEOUT = 3,
    QTF_SIG_QTFSIGNAL = 4,   // a signal defined in Fortran (QtfSignalSource)
    // widgets (1000..1999): generated in shim/qtf_widgets.cpp from spec/widgets.toml
    // gui (2000..2999): generated in shim/qtf_gui.cpp from spec/gui.toml
};

// Signal arguments passed to the Fortran dispatcher (mirrors type(qtf_args) in
// src/core/qt_c_util.f90). `s` and `p` (an event or painter) are borrowed:
// valid only for the duration of the call.
struct qtf_args {
    int64_t i[4];
    double d[4];
    const char *s;
    void *p;
    int32_t slen;
};

typedef void (*qtf_dispatch_fn)(int slot, const qtf_args *args);
typedef void (*qtf_release_fn)(int slot);

// A Fortran slot id owned by a connection. When Qt destroys the connection
// (sender/context deleted, single-shot fired), the Fortran slot is released.
// qtf_disconnect releases it early: the ref is then dead (emits are ignored)
// until its last owner lets go of it.
struct qtf_slot_ref {
    explicit qtf_slot_ref(int id);
    ~qtf_slot_ref();
    qtf_slot_ref(const qtf_slot_ref &) = delete;
    qtf_slot_ref &operator=(const qtf_slot_ref &) = delete;
    const int id;
    bool alive = true;
    QMetaObject::Connection connection;   // the Qt connection, if made with QObject::connect
};
using qtf_slot = std::shared_ptr<qtf_slot_ref>;

inline qtf_slot qtf_make_slot(int id) { return std::make_shared<qtf_slot_ref>(id); }

// Remember the Qt connection that owns `slot` (so it can be disconnected).
inline bool qtf_track(const qtf_slot &slot, const QMetaObject::Connection &c) {
    slot->connection = c;
    return bool(c);
}

// Emit to every live slot of `slots` (iterating over a copy: a slot may connect
// more); returns the number of slots called.
int qtf_emit_all(const std::vector<qtf_slot> &slots_, const qtf_args &args);

// Invoke the Fortran slot.
void qtf_emit(const qtf_slot &slot, const qtf_args &args);
void qtf_emit(const qtf_slot &slot);
void qtf_emit(const qtf_slot &slot, const QString &s);
void qtf_emit_bool(const qtf_slot &slot, bool b);
void qtf_emit_int(const qtf_slot &slot, int i);
void qtf_emit_double(const qtf_slot &slot, double d);
void qtf_emit_ptr(const qtf_slot &slot, void *p);  // event or painter, borrowed
void qtf_emit_ints(const qtf_slot &slot, std::initializer_list<int> ints);   // up to 4
void qtf_emit_ptr_ints(const qtf_slot &slot, void *p, std::initializer_list<int> ints);
void qtf_emit_ints_string(const qtf_slot &slot, std::initializer_list<int> ints, const QString &s);

// Connect `signal` of `sender` to Fortran slot `slot`; returns false on failure.
typedef bool (*qtf_connector_fn)(void *sender, const qtf_slot &slot);
bool qtf_register_connector(int signal, qtf_connector_fn fn);

// An object pointer returned through an output argument (`qtf_handle *x`).
typedef void *qtf_handle;

// Strings returned to Fortran are malloc'd UTF-8 buffers, released by qtf_free.
char *qtf_to_c(const QString &s, int *len);

// Bytes for Fortran: a malloc'd copy (released by qtf_free) and its length,
// passed as they are, not decoded and re-encoded.
char *qtf_bytes(const QByteArray &b, int *len);

// A memory address for Fortran (a type(c_ptr)).
inline void *qtf_address(const void *p) { return const_cast<void *>(p); }

// String lists are returned as one malloc'd buffer of NUL-terminated strings.
char *qtf_list_to_c(const QStringList &list, int *len);

// Integer lists are returned as a malloc'd array of `len` ints, released by qtf_free.
int *qtf_ints_to_c(const QList<int> &list, int *len);

// Object arrays: a Fortran array of handles as a list, and a list returned as
// a malloc'd array of `len` pointers (released by qtf_free).
template <typename T> QList<T *> qtf_objects(void **p, int n) {
    QList<T *> list;
    for (int i = 0; i < n; ++i) list << static_cast<T *>(p[i]);
    return list;
}

template <typename T> void **qtf_objects_to_c(const QList<T *> &list, int *len) {
    *len = static_cast<int>(list.size());
    void **p = static_cast<void **>(std::malloc(sizeof(void *) * (list.size() + 1)));
    for (qsizetype i = 0; i < list.size(); ++i) p[i] = list[i];
    return p;
}

// A Fortran character array (n items of `itemlen` bytes, blank padded) as a
// string list, with trailing blanks removed from each item.
QStringList qtf_qstringlist(const char *s, int itemlen, int n);

// A Fortran integer array as a list.
QList<int> qtf_intlist(const int *v, int n);

// Items dragged from a Fortran-backed model (QtfTableModel, QtfListModel,
// QtfTreeModel): their rows or nodes, under MIME type QTF_MIME_ITEMS, together
// with the process and model they come from.
#define QTF_MIME_ITEMS "application/x-qtf-items"
class QMimeData;
void qtf_set_items(QMimeData *mime, const void *source, const QList<int> &items);
QList<int> qtf_items(const QMimeData *mime);                    // empty if none
bool qtf_items_from(const QMimeData *mime, const void *source);   // dragged from `source`?

inline QString qtf_qstring(const char *s, int len) { return QString::fromUtf8(s, len); }

inline int qtf_bool(bool b) { return b ? 1 : 0; }
