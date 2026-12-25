'use client'

import { motion, useReducedMotion } from 'framer-motion'

const stills = [
  { src: '/media/tehran.jpg', alt: 'نمای شب تهران از برج میلاد', cap: 'تهران، شب' },
  { src: '/media/fiber.jpg', alt: 'رشتهٔ فیبر نوری زیر میکروسکوپ', cap: 'فیبر نوری' },
  { src: '/media/room.jpg', alt: 'ردیف سرورها در یک مرکز داده', cap: 'اتاق سرور · مرجع' },
]

export default function MediaReel() {
  const reduce = useReducedMotion()
  return (
    <section className="mb-5 grid gap-2" aria-label="عکس و فیلم">
      <motion.figure
        className="relative overflow-hidden border border-[#232833] bg-black"
        initial={reduce ? false : { opacity: 0, y: 10 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.45, ease: [0.16, 1, 0.3, 1] }}
      >
        <video
          className="aspect-video w-full object-cover"
          src="/media/core.mp4"
          poster="/media/tehran.jpg"
          autoPlay={reduce !== true}
          muted
          loop
          playsInline
        />
        <figcaption className="absolute bottom-2 right-2 bg-[#08090c]/80 px-2 py-0.5 text-[11px] text-[#f4f4f5]">
          فیلم هسته · طراحی‌شده، نه پخش زنده
        </figcaption>
      </motion.figure>
      <div className="grid gap-2 sm:grid-cols-3">
        {stills.map((s, i) => (
          <motion.figure
            key={s.src}
            className="relative overflow-hidden border border-[#232833]"
            initial={reduce ? false : { opacity: 0, y: 12 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ delay: reduce ? 0 : 0.08 * (i + 1), duration: 0.4, ease: [0.16, 1, 0.3, 1] }}
          >
            <img src={s.src} alt={s.alt} className="h-36 w-full object-cover" />
            <figcaption className="absolute bottom-2 right-2 bg-[#08090c]/80 px-2 py-0.5 text-[11px] text-[#f4f4f5]">
              {s.cap}
            </figcaption>
          </motion.figure>
        ))}
      </div>
      <p className="text-[11px] text-[#858b98]">
        عکس‌ها واقعی‌اند و از ویکی‌مدیا آمده‌اند. دوربین این پنل نیستند.
      </p>
    </section>
  )
}
