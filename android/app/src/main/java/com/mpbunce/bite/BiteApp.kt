package com.mpbunce.bite

import android.app.Application
import com.mpbunce.bite.data.BiteDatabase

class BiteApp : Application() {
    val database: BiteDatabase by lazy { BiteDatabase.get(this) }
}
