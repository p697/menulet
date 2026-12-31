package com.ziweiliu.xiaojiudan.ui.paint

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.RectF
import androidx.core.graphics.createBitmap
import com.ziweiliu.xiaojiudan.core.*

/** Prints the pages that take their form from a drawn scene: 睡莲 by `LilyPond`, 铜版 by `CopperPlate` and 点彩 by `DotsLawn`. By the processor, so they look the same on every device. */
internal object SceneEasel {
    /** `cup` lends one drink's picture at a time, with where the whole of it lies in page widths. */
    fun paint(context: Context, job: PrintJob.Lily, width: Int, hurry: Boolean = false, keep: () -> Unit = {}, cup: (Int) -> Pair<Bitmap, RectF>): Bitmap =
        sheet(LilyPond(job, width, hurry, keep).paint(scene(context, "lily")) { lent(cup(it)) }, width)
    fun paint(context: Context, job: PrintJob.Engraving, width: Int, hurry: Boolean = false, keep: () -> Unit = {}, cup: (Int) -> Pair<Bitmap, RectF>): Bitmap =
        sheet(CopperPlate(job, width, hurry, keep).paint(scene(context, "engraving")) { lent(cup(it)) }, width)
    fun paint(context: Context, job: PrintJob.Dots, width: Int, hurry: Boolean = false, keep: () -> Unit = {}, cup: (Int) -> Pair<Bitmap, RectF>): Bitmap =
        sheet(DotsLawn(job, width, hurry, keep).paint(scene(context, "dots")) { lent(cup(it)) }, width)

    private fun scene(context: Context, name: String): PaintPicture = context.assets.open("Coast/scenes/$name.webp").use { checkNotNull(BitmapFactory.decodeStream(it)) { "no scene $name" } }.let { image -> picture(image).also { image.recycle() } }
    private fun picture(image: Bitmap) = PaintPicture(IntArray(image.width * image.height).also { image.getPixels(it, 0, image.width, 0, 0, image.width, image.height) }, image.width, image.height)
    private fun lent(cup: Pair<Bitmap, RectF>) = cup.let { (image, at) -> PaintedCup(picture(image), MenuRect(at.left.toDouble(), at.top.toDouble(), at.width().toDouble(), at.height().toDouble())) }
    private fun sheet(pixels: IntArray, width: Int) = (pixels.size / width).let { height -> createBitmap(width, height).also { it.setPixels(pixels, 0, width, 0, 0, width, height) } }
}
