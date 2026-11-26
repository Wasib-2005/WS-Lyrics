/****************************************************************************
** Meta object code from reading C++ file 'lockbridge.h'
**
** Created by: The Qt Meta Object Compiler version 69 (Qt 6.11.2)
**
** WARNING! All changes made in this file will be lost!
*****************************************************************************/

#include "../src/lockbridge.h"
#include <QtCore/qmetatype.h>

#include <QtCore/qtmochelpers.h>

#include <memory>


#include <QtCore/qxptype_traits.h>
#if !defined(Q_MOC_OUTPUT_REVISION)
#error "The header file 'lockbridge.h' doesn't include <QObject>."
#elif Q_MOC_OUTPUT_REVISION != 69
#error "This file was generated using the moc from 6.11.2. It"
#error "cannot be used with the include files from this version of Qt."
#error "(The moc has changed too much.)"
#endif

#ifndef Q_CONSTINIT
#define Q_CONSTINIT
#endif

QT_WARNING_PUSH
QT_WARNING_DISABLE_DEPRECATED
QT_WARNING_DISABLE_GCC("-Wuseless-cast")
namespace {
struct qt_meta_tag_ZN10LockBridgeE_t {};
} // unnamed namespace

template <> constexpr inline auto LockBridge::qt_create_metaobjectdata<qt_meta_tag_ZN10LockBridgeE_t>()
{
    namespace QMC = QtMocConstants;
    QtMocHelpers::StringRefStorage qt_stringData {
        "LockBridge",
        "stateChanged",
        "",
        "syncChanged",
        "audioChanged",
        "visualizerActiveChanged",
        "listenAlwaysChanged",
        "pluginDirChanged",
        "ignoredAppsChanged",
        "pollDaemon",
        "onSocketConnected",
        "onSocketReadyRead",
        "onSocketFinished",
        "onSocketError",
        "QAbstractSocket::SocketError",
        "err",
        "onSyncTick",
        "onCavaOutput",
        "onCavaFinished",
        "onAudioDecayTick",
        "setBackendPort",
        "port",
        "forceRefresh",
        "sampleWallpaperColors",
        "QVariantMap",
        "urlOrPath",
        "resolveWallpaperPath",
        "daemonReady",
        "hasPlayer",
        "isPlaying",
        "playbackStatus",
        "playerIdentity",
        "trackTitle",
        "trackArtist",
        "trackAlbum",
        "artUrl",
        "sourceName",
        "sourceLabel",
        "lyricsStatus",
        "isSynced",
        "lines",
        "QVariantList",
        "durationMs",
        "effectivePositionMs",
        "currentLineIndex",
        "lineProgress",
        "audioBars",
        "audioEnergy",
        "audioBass",
        "visualizerActive",
        "listenAlways",
        "pluginDir",
        "ignoredApps",
        "audioSuppressedByIgnore"
    };

    QtMocHelpers::UintData qt_methods {
        // Signal 'stateChanged'
        QtMocHelpers::SignalData<void()>(1, 2, QMC::AccessPublic, QMetaType::Void),
        // Signal 'syncChanged'
        QtMocHelpers::SignalData<void()>(3, 2, QMC::AccessPublic, QMetaType::Void),
        // Signal 'audioChanged'
        QtMocHelpers::SignalData<void()>(4, 2, QMC::AccessPublic, QMetaType::Void),
        // Signal 'visualizerActiveChanged'
        QtMocHelpers::SignalData<void()>(5, 2, QMC::AccessPublic, QMetaType::Void),
        // Signal 'listenAlwaysChanged'
        QtMocHelpers::SignalData<void()>(6, 2, QMC::AccessPublic, QMetaType::Void),
        // Signal 'pluginDirChanged'
        QtMocHelpers::SignalData<void()>(7, 2, QMC::AccessPublic, QMetaType::Void),
        // Signal 'ignoredAppsChanged'
        QtMocHelpers::SignalData<void()>(8, 2, QMC::AccessPublic, QMetaType::Void),
        // Slot 'pollDaemon'
        QtMocHelpers::SlotData<void()>(9, 2, QMC::AccessPrivate, QMetaType::Void),
        // Slot 'onSocketConnected'
        QtMocHelpers::SlotData<void()>(10, 2, QMC::AccessPrivate, QMetaType::Void),
        // Slot 'onSocketReadyRead'
        QtMocHelpers::SlotData<void()>(11, 2, QMC::AccessPrivate, QMetaType::Void),
        // Slot 'onSocketFinished'
        QtMocHelpers::SlotData<void()>(12, 2, QMC::AccessPrivate, QMetaType::Void),
        // Slot 'onSocketError'
        QtMocHelpers::SlotData<void(QAbstractSocket::SocketError)>(13, 2, QMC::AccessPrivate, QMetaType::Void, {{
            { 0x80000000 | 14, 15 },
        }}),
        // Slot 'onSyncTick'
        QtMocHelpers::SlotData<void()>(16, 2, QMC::AccessPrivate, QMetaType::Void),
        // Slot 'onCavaOutput'
        QtMocHelpers::SlotData<void()>(17, 2, QMC::AccessPrivate, QMetaType::Void),
        // Slot 'onCavaFinished'
        QtMocHelpers::SlotData<void()>(18, 2, QMC::AccessPrivate, QMetaType::Void),
        // Slot 'onAudioDecayTick'
        QtMocHelpers::SlotData<void()>(19, 2, QMC::AccessPrivate, QMetaType::Void),
        // Method 'setBackendPort'
        QtMocHelpers::MethodData<void(int)>(20, 2, QMC::AccessPublic, QMetaType::Void, {{
            { QMetaType::Int, 21 },
        }}),
        // Method 'forceRefresh'
        QtMocHelpers::MethodData<void()>(22, 2, QMC::AccessPublic, QMetaType::Void),
        // Method 'sampleWallpaperColors'
        QtMocHelpers::MethodData<QVariantMap(const QString &)>(23, 2, QMC::AccessPublic, 0x80000000 | 24, {{
            { QMetaType::QString, 25 },
        }}),
        // Method 'resolveWallpaperPath'
        QtMocHelpers::MethodData<QString(const QString &)>(26, 2, QMC::AccessPublic, QMetaType::QString, {{
            { QMetaType::QString, 25 },
        }}),
    };
    QtMocHelpers::UintData qt_properties {
        // property 'daemonReady'
        QtMocHelpers::PropertyData<bool>(27, QMetaType::Bool, QMC::DefaultPropertyFlags, 0),
        // property 'hasPlayer'
        QtMocHelpers::PropertyData<bool>(28, QMetaType::Bool, QMC::DefaultPropertyFlags, 0),
        // property 'isPlaying'
        QtMocHelpers::PropertyData<bool>(29, QMetaType::Bool, QMC::DefaultPropertyFlags, 0),
        // property 'playbackStatus'
        QtMocHelpers::PropertyData<QString>(30, QMetaType::QString, QMC::DefaultPropertyFlags, 0),
        // property 'playerIdentity'
        QtMocHelpers::PropertyData<QString>(31, QMetaType::QString, QMC::DefaultPropertyFlags, 0),
        // property 'trackTitle'
        QtMocHelpers::PropertyData<QString>(32, QMetaType::QString, QMC::DefaultPropertyFlags, 0),
        // property 'trackArtist'
        QtMocHelpers::PropertyData<QString>(33, QMetaType::QString, QMC::DefaultPropertyFlags, 0),
        // property 'trackAlbum'
        QtMocHelpers::PropertyData<QString>(34, QMetaType::QString, QMC::DefaultPropertyFlags, 0),
        // property 'artUrl'
        QtMocHelpers::PropertyData<QString>(35, QMetaType::QString, QMC::DefaultPropertyFlags, 0),
        // property 'sourceName'
        QtMocHelpers::PropertyData<QString>(36, QMetaType::QString, QMC::DefaultPropertyFlags, 0),
        // property 'sourceLabel'
        QtMocHelpers::PropertyData<QString>(37, QMetaType::QString, QMC::DefaultPropertyFlags, 0),
        // property 'lyricsStatus'
        QtMocHelpers::PropertyData<QString>(38, QMetaType::QString, QMC::DefaultPropertyFlags, 0),
        // property 'isSynced'
        QtMocHelpers::PropertyData<bool>(39, QMetaType::Bool, QMC::DefaultPropertyFlags, 0),
        // property 'lines'
        QtMocHelpers::PropertyData<QVariantList>(40, 0x80000000 | 41, QMC::DefaultPropertyFlags | QMC::EnumOrFlag, 0),
        // property 'durationMs'
        QtMocHelpers::PropertyData<double>(42, QMetaType::Double, QMC::DefaultPropertyFlags, 0),
        // property 'effectivePositionMs'
        QtMocHelpers::PropertyData<double>(43, QMetaType::Double, QMC::DefaultPropertyFlags, 1),
        // property 'currentLineIndex'
        QtMocHelpers::PropertyData<int>(44, QMetaType::Int, QMC::DefaultPropertyFlags, 1),
        // property 'lineProgress'
        QtMocHelpers::PropertyData<double>(45, QMetaType::Double, QMC::DefaultPropertyFlags, 1),
        // property 'audioBars'
        QtMocHelpers::PropertyData<QVariantList>(46, 0x80000000 | 41, QMC::DefaultPropertyFlags | QMC::EnumOrFlag, 2),
        // property 'audioEnergy'
        QtMocHelpers::PropertyData<double>(47, QMetaType::Double, QMC::DefaultPropertyFlags, 2),
        // property 'audioBass'
        QtMocHelpers::PropertyData<double>(48, QMetaType::Double, QMC::DefaultPropertyFlags, 2),
        // property 'visualizerActive'
        QtMocHelpers::PropertyData<bool>(49, QMetaType::Bool, QMC::DefaultPropertyFlags | QMC::Writable | QMC::StdCppSet, 3),
        // property 'listenAlways'
        QtMocHelpers::PropertyData<bool>(50, QMetaType::Bool, QMC::DefaultPropertyFlags | QMC::Writable | QMC::StdCppSet, 4),
        // property 'pluginDir'
        QtMocHelpers::PropertyData<QString>(51, QMetaType::QString, QMC::DefaultPropertyFlags | QMC::Writable | QMC::StdCppSet, 5),
        // property 'ignoredApps'
        QtMocHelpers::PropertyData<QString>(52, QMetaType::QString, QMC::DefaultPropertyFlags | QMC::Writable | QMC::StdCppSet, 6),
        // property 'audioSuppressedByIgnore'
        QtMocHelpers::PropertyData<bool>(53, QMetaType::Bool, QMC::DefaultPropertyFlags, 0),
    };
    QtMocHelpers::UintData qt_enums {
    };
    return QtMocHelpers::metaObjectData<LockBridge, qt_meta_tag_ZN10LockBridgeE_t>(QMC::MetaObjectFlag{}, qt_stringData,
            qt_methods, qt_properties, qt_enums);
}
Q_CONSTINIT const QMetaObject LockBridge::staticMetaObject = { {
    QMetaObject::SuperData::link<QObject::staticMetaObject>(),
    qt_staticMetaObjectStaticContent<qt_meta_tag_ZN10LockBridgeE_t>.stringdata,
    qt_staticMetaObjectStaticContent<qt_meta_tag_ZN10LockBridgeE_t>.data,
    qt_static_metacall,
    nullptr,
    qt_staticMetaObjectRelocatingContent<qt_meta_tag_ZN10LockBridgeE_t>.metaTypes,
    nullptr
} };

void LockBridge::qt_static_metacall(QObject *_o, QMetaObject::Call _c, int _id, void **_a)
{
    auto *_t = static_cast<LockBridge *>(_o);
    if (_c == QMetaObject::InvokeMetaMethod) {
        switch (_id) {
        case 0: _t->stateChanged(); break;
        case 1: _t->syncChanged(); break;
        case 2: _t->audioChanged(); break;
        case 3: _t->visualizerActiveChanged(); break;
        case 4: _t->listenAlwaysChanged(); break;
        case 5: _t->pluginDirChanged(); break;
        case 6: _t->ignoredAppsChanged(); break;
        case 7: _t->pollDaemon(); break;
        case 8: _t->onSocketConnected(); break;
        case 9: _t->onSocketReadyRead(); break;
        case 10: _t->onSocketFinished(); break;
        case 11: _t->onSocketError((*reinterpret_cast<std::add_pointer_t<QAbstractSocket::SocketError>>(_a[1]))); break;
        case 12: _t->onSyncTick(); break;
        case 13: _t->onCavaOutput(); break;
        case 14: _t->onCavaFinished(); break;
        case 15: _t->onAudioDecayTick(); break;
        case 16: _t->setBackendPort((*reinterpret_cast<std::add_pointer_t<int>>(_a[1]))); break;
        case 17: _t->forceRefresh(); break;
        case 18: { QVariantMap _r = _t->sampleWallpaperColors((*reinterpret_cast<std::add_pointer_t<QString>>(_a[1])));
            if (_a[0]) *reinterpret_cast<QVariantMap*>(_a[0]) = std::move(_r); }  break;
        case 19: { QString _r = _t->resolveWallpaperPath((*reinterpret_cast<std::add_pointer_t<QString>>(_a[1])));
            if (_a[0]) *reinterpret_cast<QString*>(_a[0]) = std::move(_r); }  break;
        default: ;
        }
    }
    if (_c == QMetaObject::IndexOfMethod) {
        if (QtMocHelpers::indexOfMethod<void (LockBridge::*)()>(_a, &LockBridge::stateChanged, 0))
            return;
        if (QtMocHelpers::indexOfMethod<void (LockBridge::*)()>(_a, &LockBridge::syncChanged, 1))
            return;
        if (QtMocHelpers::indexOfMethod<void (LockBridge::*)()>(_a, &LockBridge::audioChanged, 2))
            return;
        if (QtMocHelpers::indexOfMethod<void (LockBridge::*)()>(_a, &LockBridge::visualizerActiveChanged, 3))
            return;
        if (QtMocHelpers::indexOfMethod<void (LockBridge::*)()>(_a, &LockBridge::listenAlwaysChanged, 4))
            return;
        if (QtMocHelpers::indexOfMethod<void (LockBridge::*)()>(_a, &LockBridge::pluginDirChanged, 5))
            return;
        if (QtMocHelpers::indexOfMethod<void (LockBridge::*)()>(_a, &LockBridge::ignoredAppsChanged, 6))
            return;
    }
    if (_c == QMetaObject::ReadProperty) {
        void *_v = _a[0];
        switch (_id) {
        case 0: *reinterpret_cast<bool*>(_v) = _t->daemonReady(); break;
        case 1: *reinterpret_cast<bool*>(_v) = _t->hasPlayer(); break;
        case 2: *reinterpret_cast<bool*>(_v) = _t->isPlaying(); break;
        case 3: *reinterpret_cast<QString*>(_v) = _t->playbackStatus(); break;
        case 4: *reinterpret_cast<QString*>(_v) = _t->playerIdentity(); break;
        case 5: *reinterpret_cast<QString*>(_v) = _t->trackTitle(); break;
        case 6: *reinterpret_cast<QString*>(_v) = _t->trackArtist(); break;
        case 7: *reinterpret_cast<QString*>(_v) = _t->trackAlbum(); break;
        case 8: *reinterpret_cast<QString*>(_v) = _t->artUrl(); break;
        case 9: *reinterpret_cast<QString*>(_v) = _t->sourceName(); break;
        case 10: *reinterpret_cast<QString*>(_v) = _t->sourceLabel(); break;
        case 11: *reinterpret_cast<QString*>(_v) = _t->lyricsStatus(); break;
        case 12: *reinterpret_cast<bool*>(_v) = _t->isSynced(); break;
        case 13: *reinterpret_cast<QVariantList*>(_v) = _t->lines(); break;
        case 14: *reinterpret_cast<double*>(_v) = _t->durationMs(); break;
        case 15: *reinterpret_cast<double*>(_v) = _t->effectivePositionMs(); break;
        case 16: *reinterpret_cast<int*>(_v) = _t->currentLineIndex(); break;
        case 17: *reinterpret_cast<double*>(_v) = _t->lineProgress(); break;
        case 18: *reinterpret_cast<QVariantList*>(_v) = _t->audioBars(); break;
        case 19: *reinterpret_cast<double*>(_v) = _t->audioEnergy(); break;
        case 20: *reinterpret_cast<double*>(_v) = _t->audioBass(); break;
        case 21: *reinterpret_cast<bool*>(_v) = _t->visualizerActive(); break;
        case 22: *reinterpret_cast<bool*>(_v) = _t->listenAlways(); break;
        case 23: *reinterpret_cast<QString*>(_v) = _t->pluginDir(); break;
        case 24: *reinterpret_cast<QString*>(_v) = _t->ignoredApps(); break;
        case 25: *reinterpret_cast<bool*>(_v) = _t->audioSuppressedByIgnore(); break;
        default: break;
        }
    }
    if (_c == QMetaObject::WriteProperty) {
        void *_v = _a[0];
        switch (_id) {
        case 21: _t->setVisualizerActive(*reinterpret_cast<bool*>(_v)); break;
        case 22: _t->setListenAlways(*reinterpret_cast<bool*>(_v)); break;
        case 23: _t->setPluginDir(*reinterpret_cast<QString*>(_v)); break;
        case 24: _t->setIgnoredApps(*reinterpret_cast<QString*>(_v)); break;
        default: break;
        }
    }
}

const QMetaObject *LockBridge::metaObject() const
{
    return QObject::d_ptr->metaObject ? QObject::d_ptr->dynamicMetaObject() : &staticMetaObject;
}

void *LockBridge::qt_metacast(const char *_clname)
{
    if (!_clname) return nullptr;
    if (!strcmp(_clname, qt_staticMetaObjectStaticContent<qt_meta_tag_ZN10LockBridgeE_t>.strings))
        return static_cast<void*>(this);
    return QObject::qt_metacast(_clname);
}

int LockBridge::qt_metacall(QMetaObject::Call _c, int _id, void **_a)
{
    _id = QObject::qt_metacall(_c, _id, _a);
    if (_id < 0)
        return _id;
    if (_c == QMetaObject::InvokeMetaMethod) {
        if (_id < 20)
            qt_static_metacall(this, _c, _id, _a);
        _id -= 20;
    }
    if (_c == QMetaObject::RegisterMethodArgumentMetaType) {
        if (_id < 20)
            *reinterpret_cast<QMetaType *>(_a[0]) = QMetaType();
        _id -= 20;
    }
    if (_c == QMetaObject::ReadProperty || _c == QMetaObject::WriteProperty
            || _c == QMetaObject::ResetProperty || _c == QMetaObject::BindableProperty
            || _c == QMetaObject::RegisterPropertyMetaType) {
        qt_static_metacall(this, _c, _id, _a);
        _id -= 26;
    }
    return _id;
}

// SIGNAL 0
void LockBridge::stateChanged()
{
    QMetaObject::activate(this, &staticMetaObject, 0, nullptr);
}

// SIGNAL 1
void LockBridge::syncChanged()
{
    QMetaObject::activate(this, &staticMetaObject, 1, nullptr);
}

// SIGNAL 2
void LockBridge::audioChanged()
{
    QMetaObject::activate(this, &staticMetaObject, 2, nullptr);
}

// SIGNAL 3
void LockBridge::visualizerActiveChanged()
{
    QMetaObject::activate(this, &staticMetaObject, 3, nullptr);
}

// SIGNAL 4
void LockBridge::listenAlwaysChanged()
{
    QMetaObject::activate(this, &staticMetaObject, 4, nullptr);
}

// SIGNAL 5
void LockBridge::pluginDirChanged()
{
    QMetaObject::activate(this, &staticMetaObject, 5, nullptr);
}

// SIGNAL 6
void LockBridge::ignoredAppsChanged()
{
    QMetaObject::activate(this, &staticMetaObject, 6, nullptr);
}
QT_WARNING_POP
