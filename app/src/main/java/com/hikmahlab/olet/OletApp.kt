package com.hikmahlab.olet

import android.app.Application
import com.hikmahlab.olet.data.AppDatabase
import com.hikmahlab.olet.data.Repository
import com.hikmahlab.olet.data.UserPrefs

class OletApp : Application() {
    lateinit var repository: Repository
        private set
    lateinit var prefs: UserPrefs
        private set

    override fun onCreate() {
        super.onCreate()
        repository = Repository(AppDatabase.build(this))
        prefs = UserPrefs(this)
    }
}
