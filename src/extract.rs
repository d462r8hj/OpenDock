//! Inhalte aus einem Backup lesen: Nachrichten, Kontakte, Fotos.

use chrono::{DateTime, Local, TimeZone};
use std::path::Path;

use crate::backup::{Backup, FileEntry};

#[derive(Clone, Debug, Default, serde::Serialize)]
pub struct Chat {
    pub id: i64,
    pub title: String,
    pub count: usize,
    pub last: Option<DateTime<Local>>,
}

#[derive(Clone, Debug, Default, serde::Serialize)]
pub struct Message {
    pub date: Option<DateTime<Local>>,
    pub from_me: bool,
    pub sender: String,
    pub text: String,
}

#[derive(Clone, Debug, Default, serde::Serialize)]
pub struct Contact {
    pub first: String,
    pub last: String,
    pub org: String,
    pub phones: Vec<String>,
    pub emails: Vec<String>,
}

impl Contact {
    pub fn display(&self) -> String {
        let n = format!("{} {}", self.first, self.last).trim().to_string();
        if n.is_empty() {
            self.org.clone()
        } else {
            n
        }
    }
}

fn apple_time(v: i64) -> Option<DateTime<Local>> {
    if v == 0 {
        return None;
    }
    let secs = if v > 1_000_000_000_000 { v / 1_000_000_000 } else { v };
    Local.timestamp_opt(secs + 978_307_200, 0).single()
}

pub fn chats(b: &Backup, tmp: &Path) -> Result<Vec<Chat>, String> {
    let db = b.open_sqlite("HomeDomain", "Library/SMS/sms.db", tmp)?;
    let mut st = db
        .prepare(
            "SELECT c.ROWID, COALESCE(NULLIF(c.display_name,''), c.chat_identifier), count(j.message_id), max(m.date) \
             FROM chat c LEFT JOIN chat_message_join j ON j.chat_id=c.ROWID LEFT JOIN message m ON m.ROWID=j.message_id \
             GROUP BY c.ROWID ORDER BY max(m.date) DESC",
        )
        .map_err(|e| e.to_string())?;
    let rows = st
        .query_map([], |r| {
            Ok(Chat {
                id: r.get(0)?,
                title: r.get::<_, Option<String>>(1)?.unwrap_or_default(),
                count: r.get::<_, i64>(2)? as usize,
                last: apple_time(r.get::<_, Option<i64>>(3)?.unwrap_or(0)),
            })
        })
        .map_err(|e| e.to_string())?;
    Ok(rows.flatten().collect())
}

pub fn messages(b: &Backup, tmp: &Path, chat: i64) -> Result<Vec<Message>, String> {
    let db = b.open_sqlite("HomeDomain", "Library/SMS/sms.db", tmp)?;
    let mut st = db
        .prepare(
            "SELECT m.date, m.is_from_me, COALESCE(h.id,''), COALESCE(m.text,'') FROM message m \
             JOIN chat_message_join j ON j.message_id=m.ROWID LEFT JOIN handle h ON h.ROWID=m.handle_id \
             WHERE j.chat_id=?1 ORDER BY m.date",
        )
        .map_err(|e| e.to_string())?;
    let rows = st
        .query_map([chat], |r| {
            Ok(Message {
                date: apple_time(r.get::<_, Option<i64>>(0)?.unwrap_or(0)),
                from_me: r.get::<_, i64>(1)? != 0,
                sender: r.get(2)?,
                text: r.get(3)?,
            })
        })
        .map_err(|e| e.to_string())?;
    Ok(rows.flatten().collect())
}

pub fn contacts(b: &Backup, tmp: &Path) -> Result<Vec<Contact>, String> {
    let db = b.open_sqlite("HomeDomain", "Library/AddressBook/AddressBook.sqlitedb", tmp)?;
    let mut st = db
        .prepare("SELECT ROWID, COALESCE(First,''), COALESCE(Last,''), COALESCE(Organization,'') FROM ABPerson ORDER BY Last, First")
        .map_err(|e| e.to_string())?;
    let people: Vec<(i64, Contact)> = st
        .query_map([], |r| {
            Ok((r.get(0)?, Contact { first: r.get(1)?, last: r.get(2)?, org: r.get(3)?, ..Default::default() }))
        })
        .map_err(|e| e.to_string())?
        .flatten()
        .collect();
    let mut mv = db
        .prepare("SELECT record_id, property, COALESCE(value,'') FROM ABMultiValue WHERE property IN (3,4)")
        .map_err(|e| e.to_string())?;
    let vals: Vec<(i64, i64, String)> = mv
        .query_map([], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)))
        .map_err(|e| e.to_string())?
        .flatten()
        .collect();
    let mut out = vec![];
    for (id, mut c) in people {
        for (rid, prop, v) in &vals {
            if *rid == id {
                if *prop == 3 {
                    c.phones.push(v.clone());
                } else {
                    c.emails.push(v.clone());
                }
            }
        }
        out.push(c);
    }
    Ok(out)
}

pub fn photos(b: &Backup) -> Vec<FileEntry> {
    let mut v = b.files("CameraRollDomain", "Media/DCIM/");
    v.retain(|f| {
        let n = f.path.to_lowercase();
        [".jpg", ".jpeg", ".heic", ".png", ".mov", ".mp4", ".gif", ".dng"].iter().any(|e| n.ends_with(e))
    });
    v
}

pub fn export_photos(b: &Backup, dest: &Path, by_month: bool, mut log: impl FnMut(&str)) -> Result<usize, String> {
    let list = photos(b);
    let mut n = 0;
    for (i, f) in list.iter().enumerate() {
        let sub = if by_month && f.mtime > 0 {
            Local.timestamp_opt(f.mtime, 0).single().map(|d| d.format("%Y-%m").to_string()).unwrap_or_default()
        } else {
            String::new()
        };
        let out = dest.join(sub).join(f.name());
        if out.exists() {
            continue; // bereits exportiert
        }
        b.copy_to(f, &out)?;
        n += 1;
        if i % 50 == 0 {
            log(&format!("Fotos {}/{}", i + 1, list.len()));
        }
    }
    Ok(n)
}

fn csv(s: &str) -> String {
    format!("\"{}\"", s.replace('"', "\"\""))
}

pub fn export_messages(b: &Backup, tmp: &Path, dest: &Path) -> Result<usize, String> {
    std::fs::create_dir_all(dest).map_err(|e| e.to_string())?;
    let mut n = 0;
    for c in chats(b, tmp)? {
        let safe: String = c.title.chars().map(|ch| if ch.is_alphanumeric() || "+-_@. ".contains(ch) { ch } else { '_' }).collect();
        let mut out = String::from("Datum;Von;Text\n");
        for m in messages(b, tmp, c.id)? {
            let d = m.date.map(|d| d.format("%Y-%m-%d %H:%M:%S").to_string()).unwrap_or_default();
            let who = if m.from_me { "Ich".to_string() } else { m.sender.clone() };
            out.push_str(&format!("{};{};{}\n", csv(&d), csv(&who), csv(&m.text)));
        }
        std::fs::write(dest.join(format!("{}.csv", safe.trim())), out).map_err(|e| e.to_string())?;
        n += 1;
    }
    Ok(n)
}

pub fn to_vcard(cs: &[Contact]) -> String {
    let mut s = String::new();
    for c in cs {
        s.push_str("BEGIN:VCARD\r\nVERSION:3.0\r\n");
        s.push_str(&format!("N:{};{};;;\r\nFN:{}\r\n", c.last, c.first, c.display()));
        if !c.org.is_empty() {
            s.push_str(&format!("ORG:{}\r\n", c.org));
        }
        for p in &c.phones {
            s.push_str(&format!("TEL;TYPE=CELL:{p}\r\n"));
        }
        for e in &c.emails {
            s.push_str(&format!("EMAIL:{e}\r\n"));
        }
        s.push_str("END:VCARD\r\n");
    }
    s
}
