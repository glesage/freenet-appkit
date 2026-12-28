package org.freenet.appkit

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.io.File
import java.io.FileOutputStream
import java.nio.channels.FileChannel
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.nio.file.StandardOpenOption
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import org.freenet.mobile.SecretKeyStore
import org.freenet.mobile.SecretKeyStoreException

/**
 * Keeps the node's secrets key encrypted under a key that never leaves this
 * device's Android Keystore. The encrypted copy is a file in [dir]; without
 * this device it cannot be opened.
 *
 * Get one from [NodeDirectories.keyStore], so every data directory has its own
 * key.
 */
class KeystoreKeyStore internal constructor(
    private val folder: String,
    private val dir: File,
) : SecretKeyStore {
    override fun load(name: String): ByteArray? = translate("read") {
        val file = File(dir, name)
        // Only a missing file is "no key". One that cannot be opened is an
        // error: the node must not make a new key then.
        if (!file.exists()) return@translate null
        val sealed = file.readBytes()
        require(sealed.size > IV_BYTES) { "the stored key is damaged" }
        val wrapping = wrappingKey(name) ?: error("the Android Keystore no longer has its key")
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.DECRYPT_MODE, wrapping, GCMParameterSpec(TAG_BITS, sealed, 0, IV_BYTES))
        cipher.doFinal(sealed, IV_BYTES, sealed.size - IV_BYTES)
    }

    override fun save(name: String, key: ByteArray) = translate("write") {
        val file = File(dir, name)
        check(!file.exists()) { "there is already a key" }
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, wrappingKey(name) ?: newWrappingKey(name))
        val sealed = cipher.iv + cipher.doFinal(key)
        dir.mkdirs()
        val partial = File(dir, "$name.tmp")
        FileOutputStream(partial).use {
            it.write(sealed)
            it.fd.sync()
        }
        Files.move(partial.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE)
        // The node deletes its own copy next, so the names must be on disk too.
        for (parent in listOfNotNull(dir, dir.parentFile)) {
            FileChannel.open(parent.toPath(), StandardOpenOption.READ).use { it.force(true) }
        }
    }

    private fun alias(name: String) = "org.freenet.appkit.$folder.$name"

    private fun wrappingKey(name: String): SecretKey? =
        KeyStore.getInstance(PROVIDER).apply { load(null) }.getKey(alias(name), null) as SecretKey?

    private fun newWrappingKey(name: String): SecretKey =
        KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, PROVIDER).run {
            init(
                KeyGenParameterSpec.Builder(
                    alias(name), KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
                )
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build()
            )
            generateKey()
        }

    private fun <T> translate(action: String, body: () -> T): T = try {
        body()
    } catch (e: Exception) {
        throw SecretKeyStoreException.Failed("Android Keystore $action failed: $e")
    }

    private companion object {
        const val PROVIDER = "AndroidKeyStore"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
        const val IV_BYTES = 12
        const val TAG_BITS = 128
    }
}
