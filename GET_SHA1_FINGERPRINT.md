# How to Get SHA-1 Fingerprint for Android

The SHA-1 fingerprint is required for Google Sign-In on Android. Here's how to get it:

## 🔍 Method 1: Using keytool (Command Line)

### For Windows:

1. **Open Command Prompt or PowerShell**
   - Press `Win + R`, type `cmd`, and press Enter
   - OR open PowerShell

2. **Run this command:**
   ```bash
   keytool -list -v -alias androiddebugkey -keystore "%USERPROFILE%\.android\debug.keystore" -storepass android -keypass android
   ```

3. **Look for the SHA-1 line:**
   ```
   Certificate fingerprints:
        SHA1: 3F:B5:2E:89:B9:CF:41:41:58:C3:7A:46:A0:C7:22:F6:4A:9C:B2:BA
        SHA256: ...
   ```

4. **Copy the SHA-1 value** (the long string with colons like `3F:B5:2E:89:...`)

### For Mac/Linux:

1. **Open Terminal**

2. **Run this command:**
   ```bash
   keytool -list -v -alias androiddebugkey -keystore ~/.android/debug.keystore -storepass android -keypass android
   ```

3. **Look for the SHA-1 line** and copy it

---

## 🔍 Method 2: Using Gradle (Alternative)

If the above doesn't work, you can use Gradle:

1. **Open Terminal/Command Prompt in your project root**

2. **For Windows, run:**
   ```bash
   cd android
   gradlew signingReport
   ```

3. **For Mac/Linux, run:**
   ```bash
   cd android
   ./gradlew signingReport
   ```

4. **Look for the output** - it will show SHA-1 and SHA-256 fingerprints

---

## 🔍 Method 3: Using Android Studio

1. **Open Android Studio**
2. **Open your project**
3. **Click on "Gradle" tab** (usually on the right side)
4. **Navigate to:** `YourApp > Tasks > android > signingReport`
5. **Double-click on `signingReport`**
6. **Check the "Run" tab** at the bottom
7. **Look for SHA1** in the output

---

## 📋 What to Copy

You need to copy the **SHA-1** fingerprint. It looks like this:
```
3F:B5:2E:89:B9:CF:41:41:58:C3:7A:46:A0:C7:22:F6:4A:9C:B2:BA
```

**Important:**
- You can use it **with colons** (as shown above)
- OR **without colons** (like `3FB52E89B9CF414158C37A46A0C722F64A9CB2BA`)
- Both formats work in Google Cloud Console

---

## 🚨 Troubleshooting

### Issue: "keytool: command not found"

**Solution:** You need Java installed. The `keytool` comes with Java.

1. **Check if Java is installed:**
   ```bash
   java -version
   ```

2. **If not installed, download Java:**
   - Windows: Download from [Oracle](https://www.oracle.com/java/technologies/downloads/) or use [OpenJDK](https://adoptium.net/)
   - Mac: `brew install openjdk`
   - Linux: `sudo apt-get install openjdk-11-jdk` (or similar)

3. **After installing, add Java to PATH:**
   - Windows: Add Java bin folder to System Environment Variables
   - Mac/Linux: Usually done automatically

### Issue: "Keystore file not found"

**Solution:** The debug keystore is created automatically when you first build the app.

1. **Try building your app first:**
   ```bash
   flutter build apk --debug
   ```

2. **Then run the keytool command again**

### Issue: "Access is denied" (Windows)

**Solution:** Run Command Prompt as Administrator:
1. Right-click on Command Prompt
2. Select "Run as administrator"
3. Try the command again

---

## ✅ After Getting SHA-1

1. **Go to [Google Cloud Console](https://console.cloud.google.com/)**
2. **Select your project**
3. **Navigate to:** APIs & Services → Credentials
4. **Open your Web Application OAuth Client**
5. **Scroll to "SHA certificate fingerprints"**
6. **Click "+ Add fingerprint"**
7. **Paste your SHA-1 fingerprint**
8. **Click "Save"**

---

## 📝 Quick Reference

**Windows Command:**
```bash
keytool -list -v -alias androiddebugkey -keystore "%USERPROFILE%\.android\debug.keystore" -storepass android -keypass android
```

**Mac/Linux Command:**
```bash
keytool -list -v -alias androiddebugkey -keystore ~/.android/debug.keystore -storepass android -keypass android
```

**What to look for:**
- Find the line that says `SHA1:`
- Copy the value after `SHA1:` (with or without colons)

---

## 🎯 For Production (Release Build)

When you're ready to release your app, you'll also need the SHA-1 from your **release keystore**:

```bash
keytool -list -v -keystore /path/to/your/release-key.keystore -alias your-key-alias
```

You'll be prompted for the keystore password (not "android" - your actual password).

Add this release SHA-1 to Google Cloud Console as well.

