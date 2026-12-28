package org.freenet.appkit

import android.content.Context
import java.io.File
import java.io.IOException
import org.freenet.mobile.GatewayOverride
import org.freenet.mobile.NodeMode
import org.freenet.mobile.NodeSettings
import org.freenet.mobile.WasmBackendChoice

/**
 * Where an Android app keeps the embedded node's files.
 *
 * Stores live in the app's no-backup directory, which Android keeps across
 * launches and app updates. Logs and unpacked web apps live in the cache
 * directory, which Android may clear when the device runs low on space.
 *
 * None of it is backed up. The node's identity is one of the stored files, and
 * a second phone restored from a backup would run as the same node. A new phone
 * starts a new node, so anything kept only in the node, such as a River
 * identity, must be exported first.
 */
class NodeDirectories internal constructor(
    val data: File,
    val config: File,
    val logs: File,
    val cache: File,
    /** Holds the key to the secrets in [data]. Pass it to `MobileNode.withKeyStore`. */
    val keyStore: KeystoreKeyStore,
) {
    companion object {
        fun standard(context: Context, folder: String = "freenet"): NodeDirectories {
            val files = File(context.noBackupFilesDir, folder)
            // Earlier versions kept the stores in the backed-up files directory.
            val backedUp = File(context.filesDir, folder)
            if (!files.exists() && backedUp.exists() && !backedUp.renameTo(files)) {
                throw IOException("cannot move $backedUp to $files")
            }
            val caches = File(context.cacheDir, folder)
            val dirs = NodeDirectories(
                data = File(files, "data"),
                config = File(files, "config"),
                logs = File(caches, "logs"),
                cache = File(caches, "cache"),
                keyStore = KeystoreKeyStore(folder, File(files, "keys")),
            )
            listOf(dirs.data, dirs.config, dirs.logs, dirs.cache).forEach { it.mkdirs() }
            return dirs
        }
    }

    /** Settings for a node in [mode], rooted in these directories. */
    fun settings(
        mode: NodeMode,
        gateways: List<GatewayOverride> = emptyList(),
        preferredWsPort: UShort? = null,
        wasmBackend: WasmBackendChoice? = null,
    ) = NodeSettings(
        dataDir = data.absolutePath,
        configDir = config.absolutePath,
        logDir = logs.absolutePath,
        cacheDir = cache.absolutePath,
        mode = mode,
        preferredWsPort = preferredWsPort,
        networkPort = null,
        gateways = gateways,
        wasmBackend = wasmBackend,
        logFilter = null,
        moduleCacheBudgetBytes = null,
        maxHostingStorageBytes = null,
        maxHostingDiskBytes = null,
    )
}
