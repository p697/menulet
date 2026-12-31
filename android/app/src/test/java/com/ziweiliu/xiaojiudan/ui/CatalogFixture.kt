package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.Catalog
import java.io.File

/** The bundled drinks, read from the resources both apps share. */
internal object CatalogFixture {
    private val resources = generateSequence(File(System.getProperty("user.dir"))) { it.parentFile }.map { File(it, "Kit/Sources/Catalog/Resources") }.first { it.isDirectory }
    private fun read(name: String) = File(resources, name).readText()
    val catalog by lazy {
        Catalog.load(read("ingredients.json"), read("products.json"), resources.list()!!.filter { it.startsWith("recipes-") && it.endsWith(".json") }.sorted().map(::read), read("famous.json"))
    }
}
