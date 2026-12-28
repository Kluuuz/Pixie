# Commons Compress instantiates ZIP fields reflectively during YoutubeDL setup.
-keep class * implements org.apache.commons.compress.archivers.zip.ZipExtraField {
    public <init>();
}
