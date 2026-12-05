/* SPDX-License-Identifier: GPL-2.0 */
/*
 * Copyright (C) 2019-2020 Sultan Alsawaf <sultan@kerneltoast.com>.
 */
#ifndef _SIMPLE_LMK_H_
#define _SIMPLE_LMK_H_
#include <linux/mm_types.h> // ok

struct mm_struct;

#ifdef CONFIG_ANDROID_SIMPLE_LMK
void __simple_lmk_mm_freed(struct mm_struct *mm);

static inline void simple_lmk_mm_freed(struct mm_struct *mm)
{
	/*
	 * Victims are guaranteed to have MMF_OOM_SKIP set after exit_mmap()
	 * finishes. Use this to ignore unrelated dying processes inline.
	 */
	if (unlikely(test_bit(MMF_OOM_SKIP, &mm->flags)))
		__simple_lmk_mm_freed(mm);
}
#else
static inline void simple_lmk_mm_freed(struct mm_struct *mm)
{
}
#endif

#endif /* _SIMPLE_LMK_H_ */
