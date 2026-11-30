//! Entschlüsselung verschlüsselter iOS-Backups (Keybag, AES-Key-Unwrap, AES-CBC).
//! Nach dem öffentlich dokumentierten Verfahren für iOS 10.2 und neuer.

use aes::cipher::{generic_array::GenericArray, BlockDecrypt, BlockEncrypt, KeyInit};
use aes::Aes256;
use std::collections::HashMap;

#[derive(Default, Debug)]
pub struct Keybag {
    salt: Vec<u8>,
    iter: u32,
    dpsl: Vec<u8>,
    dpic: u32,
    /// Klassenschlüssel: Schutzklasse -> (WRAP-Flags, verpackter Schlüssel)
    wrapped: HashMap<u32, (u32, Vec<u8>)>,
    /// Entpackte Klassenschlüssel.
    keys: HashMap<u32, Vec<u8>>,
}

fn be32(b: &[u8]) -> u32 {
    let mut v = 0u32;
    for x in b.iter().take(4) {
        v = (v << 8) | *x as u32;
    }
    v
}

impl Keybag {
    pub fn parse(data: &[u8]) -> Keybag {
        let mut kb = Keybag::default();
        let mut i = 0;
        let mut seen_uuid = false;
        // Aktueller Klassenschlüssel: (Klasse, WRAP, WPKY)
        let mut cur: Option<(Option<u32>, u32, Option<Vec<u8>>)> = None;
        let flush = |kb: &mut Keybag, cur: &mut Option<(Option<u32>, u32, Option<Vec<u8>>)>| {
            if let Some((Some(c), w, Some(k))) = cur.take() {
                kb.wrapped.insert(c, (w, k));
            }
        };
        while i + 8 <= data.len() {
            let tag = &data[i..i + 4];
            let len = be32(&data[i + 4..i + 8]) as usize;
            let end = (i + 8 + len).min(data.len());
            let val = &data[i + 8..end];
            match tag {
                b"UUID" if !seen_uuid => seen_uuid = true,
                b"UUID" => {
                    flush(&mut kb, &mut cur);
                    cur = Some((None, 0, None));
                }
                b"CLAS" => {
                    if let Some(c) = cur.as_mut() {
                        c.0 = Some(be32(val));
                    }
                }
                b"WRAP" => {
                    if let Some(c) = cur.as_mut() {
                        c.1 = be32(val);
                    }
                }
                b"WPKY" => {
                    if let Some(c) = cur.as_mut() {
                        c.2 = Some(val.to_vec());
                    }
                }
                b"SALT" => kb.salt = val.to_vec(),
                b"ITER" => kb.iter = be32(val),
                b"DPSL" => kb.dpsl = val.to_vec(),
                b"DPIC" => kb.dpic = be32(val),
                _ => {}
            }
            i = end;
        }
        flush(&mut kb, &mut cur);
        kb
    }

    /// Entsperrt die Klassenschlüssel mit dem Backup-Passwort.
    pub fn unlock(&mut self, password: &str) -> Result<(), String> {
        let mut pass1 = [0u8; 32];
        if !self.dpsl.is_empty() {
            pbkdf2::pbkdf2_hmac::<sha2::Sha256>(password.as_bytes(), &self.dpsl, self.dpic, &mut pass1);
        }
        let mut key = [0u8; 32];
        let src: &[u8] = if self.dpsl.is_empty() { password.as_bytes() } else { &pass1 };
        pbkdf2::pbkdf2_hmac::<sha1::Sha1>(src, &self.salt, self.iter, &mut key);
        self.keys.clear();
        for (class, (wrap, wpky)) in &self.wrapped {
            if wrap & 2 != 0 {
                match aes_unwrap(&key, wpky) {
                    Some(k) => {
                        self.keys.insert(*class, k);
                    }
                    None => return Err("Falsches Backup-Passwort".into()),
                }
            }
        }
        if self.keys.is_empty() {
            return Err("Keybag enthält keine passwortgeschützten Schlüssel".into());
        }
        Ok(())
    }

    pub fn unwrap_for_class(&self, class: u32, wrapped: &[u8]) -> Option<Vec<u8>> {
        let ck = self.keys.get(&class)?;
        aes_unwrap(ck, wrapped)
    }
}

/// AES Key Unwrap (RFC 3394).
pub fn aes_unwrap(kek: &[u8], wrapped: &[u8]) -> Option<Vec<u8>> {
    if wrapped.len() % 8 != 0 || wrapped.len() < 24 || (kek.len() != 32 && kek.len() != 16) {
        return None;
    }
    let n = wrapped.len() / 8 - 1;
    let mut a = [0u8; 8];
    a.copy_from_slice(&wrapped[..8]);
    let mut r: Vec<[u8; 8]> = (0..n).map(|i| wrapped[8 + i * 8..16 + i * 8].try_into().unwrap()).collect();
    let dec = |block: &mut [u8; 16]| {
        if kek.len() == 32 {
            let c = Aes256::new(GenericArray::from_slice(kek));
            c.decrypt_block(GenericArray::from_mut_slice(block));
        } else {
            let c = aes::Aes128::new(GenericArray::from_slice(kek));
            c.decrypt_block(GenericArray::from_mut_slice(block));
        }
    };
    for j in (0..6).rev() {
        for i in (1..=n).rev() {
            let t = (n * j + i) as u64;
            let mut av = u64::from_be_bytes(a);
            av ^= t;
            let mut b = [0u8; 16];
            b[..8].copy_from_slice(&av.to_be_bytes());
            b[8..].copy_from_slice(&r[i - 1]);
            dec(&mut b);
            a.copy_from_slice(&b[..8]);
            r[i - 1].copy_from_slice(&b[8..]);
        }
    }
    if a != [0xA6u8; 8] {
        return None;
    }
    Some(r.concat())
}

/// AES-256-CBC mit Null-IV, ohne Padding-Prüfung (Padding wird vom Aufrufer abgeschnitten).
pub fn aes_cbc_decrypt(key: &[u8], data: &[u8]) -> Vec<u8> {
    let c = Aes256::new(GenericArray::from_slice(key));
    let mut prev = [0u8; 16];
    let mut out = Vec::with_capacity(data.len());
    for chunk in data.chunks(16) {
        if chunk.len() < 16 {
            break;
        }
        let mut b = [0u8; 16];
        b.copy_from_slice(chunk);
        let ct = b;
        c.decrypt_block(GenericArray::from_mut_slice(&mut b));
        for k in 0..16 {
            b[k] ^= prev[k];
        }
        out.extend_from_slice(&b);
        prev = ct;
    }
    out
}

pub fn strip_pkcs7(mut v: Vec<u8>) -> Vec<u8> {
    if let Some(&p) = v.last() {
        let p = p as usize;
        if p > 0 && p <= 16 && v.len() >= p && v[v.len() - p..].iter().all(|&x| x as usize == p) {
            v.truncate(v.len() - p);
        }
    }
    v
}

/// Nur für Tests: AES Key Wrap (RFC 3394).
#[allow(dead_code)]
pub fn aes_wrap(kek: &[u8], key: &[u8]) -> Vec<u8> {
    let n = key.len() / 8;
    let mut a = [0xA6u8; 8];
    let mut r: Vec<[u8; 8]> = (0..n).map(|i| key[i * 8..i * 8 + 8].try_into().unwrap()).collect();
    let c = Aes256::new(GenericArray::from_slice(kek));
    for j in 0..6 {
        for i in 1..=n {
            let mut b = [0u8; 16];
            b[..8].copy_from_slice(&a);
            b[8..].copy_from_slice(&r[i - 1]);
            c.encrypt_block(GenericArray::from_mut_slice(&mut b));
            let t = (n * j + i) as u64;
            let av = u64::from_be_bytes(b[..8].try_into().unwrap()) ^ t;
            a = av.to_be_bytes();
            r[i - 1].copy_from_slice(&b[8..]);
        }
    }
    let mut out = a.to_vec();
    out.extend(r.concat());
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn rfc3394_vector() {
        // RFC 3394, 4.6: 256-Bit-Schlüssel mit 256-Bit-KEK
        let kek = hex::decode("000102030405060708090A0B0C0D0E0F101112131415161718191A1B1C1D1E1F").unwrap();
        let key = hex::decode("00112233445566778899AABBCCDDEEFF000102030405060708090A0B0C0D0E0F").unwrap();
        let wrapped = hex::decode("28C9F404C4B810F4CBCCB35CFB87F8263F5786E2D80ED326CBC7F0E71A99F43BFB988B9B7A02DD21").unwrap();
        assert_eq!(aes_wrap(&kek, &key), wrapped);
        assert_eq!(aes_unwrap(&kek, &wrapped).unwrap(), key);
    }
}
