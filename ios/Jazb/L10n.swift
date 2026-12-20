import Foundation
import SwiftUI

enum Lang: String, CaseIterable {
    case ar
    case en
    var isRTL: Bool { self == .ar }
}

/// Every UI string in the app, in Arabic (the family default) and English.
/// Views must never hard-code copy — they look strings up here.
struct L10n {
    static let table: [String: (ar: String, en: String)] = [
        // Tabs / screens
        "tab_new": ("تنزيل جديد", "New Download"),
        "tab_queue": ("قائمة التنزيل", "Queue"),
        "tab_history": ("السجل", "History"),
        "tab_browser": ("المتصفح الداخلي", "Built-in Browser"),
        "tab_settings": ("الإعدادات", "Settings"),
        "tab_about": ("عن التطبيق", "About"),

        // New Download
        "paste_link": ("الصق رابط الفيديو أو الصفحة", "Paste a video or page link"),
        "paste": ("لصق", "Paste"),
        "fetch": ("جلب الروابط", "Fetch links"),
        "fetching": ("جارٍ الجلب…", "Fetching…"),
        "invalid_url": ("رابط غير صالح", "Invalid URL"),
        "direct_link": ("رابط مباشر", "Direct link"),
        "candidates_found": ("الروابط المكتشفة", "Found streams"),
        "main_content": ("المحتوى الرئيسي", "Main content"),
        "possible_ad": ("قد يكون إعلانًا", "Possible ad"),
        "nothing_found": ("لم يتم العثور على روابط وسائط في هذه الصفحة", "No media streams were found on this page"),
        "nothing_downloadable": ("لا يوجد محتوى قابل للتنزيل في هذه الصفحة — جرّب المتصفح المدمج", "Nothing downloadable was found on this page — try the built-in browser"),
        "error_html_page": ("وصلت صفحة ويب بدل الملف المطلوب", "A web page arrived instead of the requested file"),
        "error_not_media": ("الملف الذي وصل ليس وسائط صالحة", "What arrived is not valid media"),
        "error_stream_failed": ("تعذّر تنزيل البث؛ حاول مرة أخرى", "The stream could not be downloaded; please try again"),
        "open_in_browser_hint": ("جرّب فتح الصفحة في المتصفح الداخلي وتشغيل الفيديو هناك", "Try opening the page in the built-in browser and playing the video there"),
        "choose_format": ("اختر صيغة التنزيل", "Choose download format"),
        "format_video": ("فيديو", "Video"),
        "format_audio": ("MP3 — الصوت فقط", "MP3 — audio only"),
        "download": ("تنزيل", "Download"),
        "cancel": ("إلغاء", "Cancel"),

        // Queue
        "queue_empty": ("لا توجد تنزيلات جارية", "No active downloads"),
        "downloading": ("جارٍ التنزيل", "Downloading"),
        "paused": ("متوقف مؤقتًا", "Paused"),
        "queued": ("في الانتظار", "Queued"),
        "pause": ("إيقاف مؤقت", "Pause"),
        "resume": ("استئناف", "Resume"),

        // History
        "history_empty": ("لا توجد عناصر بعد — ستظهر التنزيلات المكتملة هنا", "Nothing here yet — completed downloads will appear here"),
        "delete": ("حذف", "Delete"),
        "play": ("تشغيل", "Play"),
        "share": ("مشاركة", "Share"),
        "status_completed": ("اكتمل", "Completed"),
        "status_failed": ("فشل", "Failed"),
        "note_playable_only": ("محفوظ للتشغيل داخل التطبيق — تعذّر تصديره إلى MP4", "Kept for in-app playback — MP4 export was not possible"),
        "note_audio_failed": ("تعذّر استخراج الصوت؛ احتُفظ بالملف الأصلي", "Audio extraction failed; the original file was kept"),
        "note_mp3_fallback": ("تعذّر إنشاء MP3 من هذا الملف؛ حُفظ الصوت بصيغة M4A", "MP3 could not be created from this file; the audio was saved as M4A"),
        "note_merge_failed": ("تعذّر دمج الصوت مع الفيديو؛ حُفظ الفيديو وحده", "The audio could not be merged; the video was saved without audio"),

        // Built-in browser
        "address_placeholder": ("ابحث أو أدخل عنوان موقع", "Search or enter a website address"),
        "go": ("اذهب", "Go"),
        "found_media": ("الوسائط المكتشفة", "Found media"),
        "browser_hint": ("تصفّح إلى الفيديو وشغّله، وستظهر روابطه هنا", "Browse to a video and play it — its streams will appear here"),

        // Settings
        "language": ("اللغة", "Language"),
        "arabic": ("العربية", "Arabic"),
        "english": ("English", "English"),
        "notifications": ("إشعارات اكتمال التنزيل", "Download completion notifications"),
        "files_note": ("تُحفظ الملفات المنزّلة في مجلد Downloads داخل التطبيق، ويمكن الوصول إليها من تطبيق «الملفات».", "Downloads are saved in the app's Downloads folder and are visible in the Files app."),
        "about_row": ("عن جَذب", "About Jazb"),

        // About
        "app_tagline": ("يسحب المحتوى إليك. ببساطة تستحقها.", "Brings the content to you — simply, as you deserve it."),
        "about_desc": ("إصدار iOS من جَذب. محركه هو المتصفح المدمج: يلتقط روابط البث من الصفحات ويحمّلها مباشرة إلى جهازك.", "The iOS edition of Jazb. Its engine is the built-in browser: it captures stream links from pages and downloads them straight to your device."),
        "version": ("الإصدار", "Version"),
        "developed_by": ("طُوِّر بواسطة", "Developed by"),
        "developer_name": ("بكر فايز", "Bakr Fayez"),

        // Notifications
        "notif_done_title": ("اكتمل التنزيل", "Download complete"),
    ]

    static func string(_ key: String, _ lang: Lang) -> String {
        guard let entry = table[key] else { return key }
        return lang == .ar ? entry.ar : entry.en
    }
}

/// Observable language state; Arabic by default, switchable in Settings,
/// persisted in UserDefaults. Drives both the strings and the layout direction.
final class LanguageManager: ObservableObject {
    @Published var lang: Lang {
        didSet { UserDefaults.standard.set(lang.rawValue, forKey: "jazb.lang") }
    }

    init() {
        let saved = UserDefaults.standard.string(forKey: "jazb.lang")
        lang = Lang(rawValue: saved ?? "") ?? .ar
    }

    func t(_ key: String) -> String { L10n.string(key, lang) }

    /// Current language without an observable subscription (for services).
    static var current: Lang {
        Lang(rawValue: UserDefaults.standard.string(forKey: "jazb.lang") ?? "") ?? .ar
    }
}
