# Muhr — Provider'lar haqida

Muhr uchta imzolash provider'ini qo'llab-quvvatlaydi: **Styx**, **Metin**, va **E-IMZO**.
Har biri arxitektura, talablar va foydalanish uslubi jihatidan farq qiladi.

---

## Taqqoslash jadvali

| | Styx | Metin | E-IMZO |
|---|---|---|---|
| Sertifikat joylashuvi | Qurilmada (Keychain) | Serverda | E-IMZO serveri |
| Imzolash | Kod orqali | Kod orqali | UI orqali (foydalanuvchi) |
| Autentifikatsiya | Parol (`.p12` shifri) | PIN kod | Foydalanuvchi o'zi |
| Internet kerakmi | Yo'q | Ha | Ha |
| Server integratsiyasi | Kerak emas | Kerak | Kerak |
| Sozlash | Kerak emas | `initialize()` | `Muhr.configure(eimzoBaseURL:)` |

---

## Styx

### Qanday ishlaydi

`.p12` / `.pfx` fayl qurilmaning **Keychain**'ida saqlanadi. Imzolash vaqtida foydalanuvchidan parol so'raladi — parol `.p12` ni ochish uchun ishlatiladi. Internet talab qilinmaydi, hamma narsa oflayn ishlaydi.

```
Foydalanuvchi     App                    Keychain
     |             |                        |
     |  .p12 yuklash va parol kiritish       |
     |------------>|                        |
     |             | saveToKeychain()       |
     |             |----------------------->|
     |             |                        |
     |  Imzolash uchun parol kiritish        |
     |------------>|                        |
     |             | getFromKeychain()      |
     |             |----------------------->|
     |             |<--- .p12 data ---------|
     |             | SecKeyCreateSignature()|
     |             |-------> signatureHex   |
```

**Xavfsizlik modeli:**
- Keychain service: `<BundleID>.styx`
- Account key: `SHA256(login + password)`
- 3 marta noto'g'ri parol → Keychain tozalanadi

### Talablar

- Internet: **kerak emas**
- Server: **kerak emas**
- Foydalanuvchi qurilmasida `.p12` / `.pfx` fayl bo'lishi kerak

### Foydalanish

**1. Sertifikat o'rnatish (bir marta):**

```swift
let certInfo = try await Muhr.styx.importCertificate(
    data: p12Data,
    password: "sertifikat_paroli",
    login: "user_login"
)

// yoki Muhr UI:
Muhr.certificatePickerView(login: "user_login") { cert in
    print("O'rnatildi: \(cert.commonName)")
}
```

**2. Imzolash:**

```swift
let data = "imzolanadigan matn".data(using: .utf8)!

let result = try await Muhr.styx.sign(
    data: data,
    password: "sertifikat_paroli",
    login: "user_login"
)
print(result.signatureHex)

// yoki Muhr UI:
Muhr.signingView(data: data, login: "user_login") { result in
    print(result.signatureHex)
}
```

**3. CMS/PKCS#7 imzolash:**

```swift
let cmsData = try await Muhr.styx.signCMS(
    data: data,
    password: "sertifikat_paroli",
    login: "user_login"
)
let cmsBase64 = cmsData.base64EncodedString()
```

---

## Metin

### Qanday ishlaydi

Sertifikat va private key **Metin serverida** saqlanadi — qurilmada hech narsa yo'q. Imzolash so'rovi server orqali o'tadi: app PIN kodni serverga yuboradi, server imzolaydi va natijani qaytaradi.

```
App                  Metin Server
 |                        |
 | initialize(baseUrl)    |
 |----------------------->|
 |                        |
 | addUser / getUser      |  <- Foydalanuvchi (O'zMSt)
 |----------------------->|
 | addCertificate(...)    |  <- Bir marta (ro'yxatdan o'tish)
 |----------------------->|
 |<--- serialNumber ------|
 |                        |
 | sign(pinCode, message, serialNumber)
 |----------------------->|
 |<--- signatureBase64 ---|
```

**Xavfsizlik modeli:**
- Private key hech qachon qurilmaga tushmaydi
- PIN noto'g'ri kiritilsa server tries'ni kamaytiradi
- PIN bloklanishi server tomonida boshqariladi

### Talablar

- **Internet**: Ha (har bir imzolashda)
- **Server**: Metin serveri URL'i (`base_url`), istalgan KMS manzili (ichki IP ham) ishlaydi
- **SDK**: MetinSDK 3.6.4 (O'z MSt 286:2024 imzo, O'z MSt 285:2024 hash)
- **Sozlash**: `initialize()` chaqirilishi shart

### Foydalanish

**1. Sozlash:**

```swift
try await Muhr.metin.initialize(
    baseUrl: "https://kms.example.uz",
    maxTryLimitPin: 5,        // ixtiyoriy: ketma-ket xato PIN limiti
    bearerToken: accessToken, // ixtiyoriy: mobile_log uchun (SDK ichida token yo'q)
    pinLength: 6,             // ixtiyoriy: PIN uzunligi talabi
    pinComplexity: true       // ixtiyoriy: takroriy/ketma-ket belgilarni taqiqlash
)

// Token yangilanganda:
Muhr.metin.updateBearerToken(newToken)
```

Yoki `ProviderConfiguration` orqali: `base_url`, `max_try_limit_pin`,
`bearer_token`, `pin_length`, `pin_complexity` (`"true"` / `"false"`).

**2. Foydalanuvchi (O'zMSt):**

```swift
// Foydalanuvchini olish
let user = try await Muhr.metin.getUser(
    pinfl: "12345678901234",
    inn: "123456789",
    dboUserId: "1001",
    passport: "AA1234567"
)

// Ro'yxatdan o'tkazish
let added = try await Muhr.metin.addUser(
    emailAddress: "user@example.com",
    commonName: "Ism Familiya",
    organizationUnitName: "Bo'lim",
    organizationName: "Tashkilot",
    streetAddress: "Manzil",
    localityName: "Toshkent",
    stateOrProvinceName: "Toshkent",
    countryName: .UZ,
    pinfl: "12345678901234",
    inn: "123456789",
    phoneNumber: "998901234567",
    dboUserId: "1001",
    position: "Direktor",
    passport: "AA1234567"
)
```

**3. Sertifikat qo'shish (bir marta):**

```swift
let result = try await Muhr.metin.addCertificate(
    userId: added.userId,
    emailAddress: "user@example.com",
    commonName: "Ism Familiya",
    organizationUnitName: "Bo'lim",
    organizationName: "Tashkilot",
    streetAddress: "Manzil",
    localityName: "Toshkent",
    stateOrProvinceName: "Toshkent",
    countryName: .UZ,
    pinfl: "12345678901234",
    inn: "123456789",
    pinCode: "123456",
    dboUserId: "1001",
    passport: "AA1234567",
    position: "Direktor"
)
// result.serialNumber ni saqlang — keyinchalik sign uchun kerak
```

O'zMSt'da `pinfl`, `inn`, `dboUserId`, `passport`, `position` majburiy.
SDK maydonlarni so'rovdan **oldin** tekshiradi va `.invalidArgument` qaytaradi:

| Maydon | Qoida |
|---|---|
| `pinfl` | 14 raqam |
| `inn` | 9 yoki 14 raqam |
| `dboUserId` | musbat butun son |
| `passport` | `AA1234567` yoki `PASUZ-AA1234567` |
| `phoneNumber` | `998XXXXXXXXX` |
| `commonName`, `organizationName`, `organizationUnitName`, `position`, `localityName`, `stateOrProvinceName` | 64 belgigacha |
| `streetAddress`, `emailAddress` | 128 belgigacha |

**4. Sertifikatni olish va o'chirish:**

```swift
// serialNumber bo'yicha
let cert = try await Muhr.metin.getCertificate(serialNumber: savedSerialNumber)

// yoki 4 maydon bo'yicha (pinfl + inn + dboUserId + passport)
let same = try await Muhr.metin.getCertificate(
    pinfl: "12345678901234", inn: "123456789",
    dboUserId: "1001", passport: "AA1234567"
)

// O'chirish serverda revoke qiladi, xato bo'lsa throw qiladi
try await Muhr.metin.deleteCertificate(serialNumber: savedSerialNumber)
try await Muhr.metin.deleteCertificate(dboUserId: "1001")
try await Muhr.metin.deleteCertificate(pinfl: "12345678901234", inn: nil)
try await Muhr.metin.clearCertificates()
```

**5. Imzolash:**

```swift
// serialNumber bilan
let signature = try await Muhr.metin.sign(
    pinCode: "123456",
    message: "imzolanadigan matn",
    serialNumber: savedSerialNumber
)

// 4 maydon bilan (pinfl + inn + dboUserId + passport)
let signature = try await Muhr.metin.sign(
    pinCode: "123456",
    message: "imzolanadigan matn",
    pinfl: "12345678901234",
    inn: "123456789",
    dboUserId: "1001",
    passport: "AA1234567"
)

// Bir nechta xabar birdan
let signatures = try await Muhr.metin.sign(
    pinCode: "123456",
    messages: ["xabar1", "xabar2"],
    serialNumber: savedSerialNumber
)
```

**6. CMS imzolash va tekshirish:**

```swift
let signedCMS = try await Muhr.metin.signCMS(
    cms: "",  // bo'sh = yangi CMS
    pinCode: "123456",
    serialNumber: savedSerialNumber
)

// pinfl/inn bilan
let signedCMS2 = try await Muhr.metin.signCMS(
    cms: signedCMS, pinCode: "123456", pinfl: "12345678901234", inn: "123456789"
)

let verification = try await Muhr.metin.verifyCMS(signedCMS)
```

**7. PIN:**

```swift
// initialize(... pinLength:, pinComplexity:) dan keyin, so'rovdan oldin
if let violation = Muhr.metin.validatePin("111111") {
    // .length, .repeatedCharacters, .sequentialCharacters
}

try await Muhr.metin.changePin(
    currentPin: "123456", newPin: "654321", serialNumber: savedSerialNumber
)
```

PIN ketma-ket `maxTryLimitPin` marta xato kiritilsa, sertifikat revoke qilinadi va
lokaldan o'chiriladi. Har xatoda `.pinCodeMismatch(message:triesCount:)`, limitga
yetganda `.certificateRevoked` qaytadi.

**8. Xatolar:**

Barcha MetinSDK xatolari `MuhrError.metin(MuhrMetinError, requiresNewCertificate: Bool)`
orqali keladi. `requiresNewCertificate == true` bo'lsa, foydalanuvchini sertifikatni
qayta yaratish oqimiga yo'naltiring.

**9. Algoritm:**

Metin sertifikatlari `SignatureAlgorithm.ozMSt286` (O'z MSt 286:2024) ni ko'rsatadi.
Apple Security bu algoritmni qo'llab-quvvatlamaydi, shu sabab `oid`, `secKeyAlgorithm`,
`secKeyAlgorithmDigest`, `hashAlgorithm`, `keySize`, `securityLevel` — `nil`. Bunday
sertifikat bilan Styx yoki Keychain orqali imzolashga urinish `unsupportedAlgorithm`
xatosini beradi.

---

## E-IMZO

### Qanday ishlaydi

E-IMZO — O'zbekiston davlat ERI tizimi. Muhr barcha network qadamlarini avtomatik boshqaradi: app faqat imzolanadigan kontent va base URL beradi.

```
App                    Muhr                  E-IMZO Server
 │                       │                        │
 │  makeSignView(string) │                        │
 │──────────────────────>│                        │
 │                       │  POST /auth            │
 │                       │  {content, fileName}   │
 │                       │───────────────────────>│
 │                       │  {siteId, documentId,  │
 │                       │   challenge}           │
 │                       │<───────────────────────│
 │                       │                        │
 │                       │  qc = siteId + documentId
 │                       │     + OzDSt1106(challenge) + CRC32
 │                       │  eimzo://sign?qc=...   │
 │                       │                        │
 │          EImzoSDK UI (QR skaner yoki NFC)       │
 │          Foydalanuvchi E-IMZO ilovasi bilan     │
 │          tasdiqlaydi                            │
 │                       │                        │
 │                       │  POST /upload          │
 │                       │  {pkcs7, documentId,   │
 │                       │   serialNumber}        │
 │                       │───────────────────────>│
 │                       │                        │
 │  onComplete(MuhrSignResult)                    │
 │<──────────────────────│                        │
```

**Xavfsizlik modeli:**
- Sertifikat E-IMZO serverida yoki foydalanuvchining ID kartasida
- App faqat UI ko'rsatadi, imzoni o'zi yaratmaydi
- Network (auth → upload) Muhr ichida boshqariladi

### Talablar

- **Internet**: Ha
- **Bundle ID ro'yxati**: `info@peachdev.uz` ga yuborish kerak
- **Kamera ruxsati**: QR skaner uchun majburiy
- **NFC** (ixtiyoriy): ID karta uchun
- **`Muhr.configure(eimzoBaseURL:)`**: App launch da chaqirilishi shart

### Sozlash

```swift
@main
struct MyApp: App {
    init() {
        Muhr.configure(
            eimzoBaseURL: URL(string: "https://your-backend.uz/api")!
        )
    }
}
```

### Foydalanish

**Matn imzolash:**

```swift
.sheet(isPresented: $showEimzo) {
    Muhr.eimzo.sign(string: "Imzolanadigan matn") { result in
        switch result {
        case .success(let res):
            print(res.signatureHex)    // PKCS7 imzo
            print(res.serialNumber ?? "") // Sertifikat raqami
        case .failure(let error):
            print(error.localizedDescription)
        }
        showEimzo = false
    }
}
```

**Data imzolash (xotiradagi binary):**

```swift
.sheet(isPresented: $showEimzo) {
    Muhr.eimzo.sign(data: pdfData, fileName: "contract.pdf") { result in
        showEimzo = false
    }
}
```

**Fayl imzolash (diskdan):**

```swift
.sheet(isPresented: $showEimzo) {
    Muhr.eimzo.sign(fileURL: pdfURL) { result in
        showEimzo = false
    }
}
```

**Encodable struct imzolash:**

```swift
struct Contract: Encodable {
    let id: Int
    let amount: Double
}

.sheet(isPresented: $showEimzo) {
    Muhr.eimzo.sign(encodable: Contract(id: 1, amount: 500_000)) { result in
        showEimzo = false
    }
}
```

**Imzo so'rovini o'zingiz yasash (manual flow):**

Imzo so'rovi ilova ichida yasaladi: `siteId`, `documentId` va `challenge` sizning
backend'ingizdan keladi. Muhr `challenge` ning OzDSt 1106 hash'ini oladi, EimzoSDK
CRC32 ni qo'shib `eimzo://sign?qc=...` havolasini yasaydi.

```swift
struct SignRequest: Identifiable {
    let id = UUID()
    let link: String
}

@State private var request: SignRequest?

// Backend javobidan keyin:
do {
    let link = try Muhr.eimzo.makeSignLink(
        siteId: session.siteId,          // 4 hex belgi
        documentId: session.documentId,  // 8, 10, 12, 14 yoki 16 hex belgi
        challenge: session.challenge
    )
    request = SignRequest(link: link)
} catch {
    // MuhrError.signingFailed — qiymat formati noto'g'ri
}

// sheet(item:) ishlating: sheet(isPresented:) havola yangilanishidan oldin ochilishi mumkin
.sheet(item: $request) { shown in
    Muhr.eimzo.sign(deepLink: shown.link) { result in
        request = nil
    }
}
```

> **Muhim:** `eimzo://` sxemasi E-IMZO ilovasiniki. Uni `Info.plist` dagi
> `CFBundleURLTypes` ga qo'shmang va `onOpenURL` bilan ushlamang — aks holda
> istalgan sayt yoki ilova SDK'ni imzo so'rovi bilan ochishi mumkin bo'ladi.

**Test rejimi:**

```swift
Muhr.configure(
    eimzoBaseURL: URL(string: "https://your-backend.uz/api")!,
    isTestMode: true  // test.e-imzo.uz ga ulanadi
)
```

> **Eslatma:** Test va production serverlaridan kelgan tokenlar bir-biri bilan mos kelmaydi.

---

## Provider tanlash bo'yicha tavsiya

| Holat | Provider |
|---|---|
| Offline ishlashi kerak, foydalanuvchi o'z `.p12` faylini boshqaradi | **Styx** |
| Bank ilovasi, server bor, qurilmada kalit kerak emas | **Metin** |
| Davlat tizimi, E-IMZO portal bilan integratsiya | **E-IMZO** |
| Bir ilovada bir nechta tizim | Hammasini bir vaqtda ishlatsa bo'ladi |
