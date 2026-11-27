/*
 * Copyright (c) 2021 Apple Inc. All rights reserved.
 */

#include <stdint.h>
#include <arm64/proc_reg.h>
#include <kern/clock.h>
#include <mach/mach_time.h>
#include <machine/atomic.h>
#include <machine/machine_routines.h>
#include <pexpert/device_tree.h>
#include <pexpert/arm64/board_config.h>


#if defined(B2L)
#include <kern/cpu_number.h>
extern bool b2l_cpu_signal_ready(unsigned cpu);
#include "b2l_gic_target.h"
/*
 * Exynos 9820 exposes the GICv2 non-secure CPU interface.  The architected
 * virtual timer is PPI 27 and is delivered as IRQ (Group 1), not Apple FIQ.
 * Firmware retains the secure-world distributor configuration.
 */
static vm_offset_t b2l_gicd;
static vm_offset_t b2l_gicc;
static uint64_t b2l_timer_irqs[MAX_CPUS];
static uint64_t b2l_signal_irqs[MAX_CPUS];
static unsigned b2l_gic_targets[MAX_CPUS];

static uint32_t
b2l_gic_read(vm_offset_t base, unsigned offset)
{
	return *(volatile uint32_t *)(base + offset);
}

static void
b2l_gic_write(vm_offset_t base, unsigned offset, uint32_t value)
{
	*(volatile uint32_t *)(base + offset) = value;
}

uint32_t
b2l_irq_ack(void)
{
	return b2l_gic_read(b2l_gicc, 0x00c); /* GICC_IAR, preserve SGI source bits */
}

void
b2l_irq_eoi(uint32_t iar)
{
	b2l_gic_write(b2l_gicc, 0x010, iar);
	__builtin_arm_dsb(DSB_SY);
}

void
b2l_send_self_ipi(void)
{
	__builtin_arm_dsb(DSB_ISHST);
	b2l_gic_write(b2l_gicd, 0xf00, (2U << 24) | 1U);
	__builtin_arm_dsb(DSB_SY);
}

void
b2l_send_ipi(unsigned cpu)
{
    if (cpu >= MAX_CPUS) panic("B2L GIC: invalid IPI CPU");
    unsigned target = __atomic_load_n(&b2l_gic_targets[cpu], __ATOMIC_ACQUIRE);
    unsigned sgir = b2l_gic_sgir(target);
    if (!sgir) panic("B2L GIC: target CPU has not initialized its interface");
    __builtin_arm_dsb(DSB_ISHST);
    b2l_gic_write(b2l_gicd, 0xf00, sgir);
    __builtin_arm_dsb(DSB_SY);
}

void
b2l_irq_record(unsigned intid)
{
    unsigned cpu = cpu_number();
    if (cpu >= MAX_CPUS) panic("B2L GIC: interrupt on unexpected CPU");
    if (intid == B2L_TIMER_INTID)
        __atomic_add_fetch(&b2l_timer_irqs[cpu], 1, __ATOMIC_RELAXED);
    else if (intid == 1)
        __atomic_add_fetch(&b2l_signal_irqs[cpu], 1, __ATOMIC_RELAXED);
}

uint64_t
b2l_cpu_irq_count(unsigned cpu, boolean_t timer)
{
    if (cpu >= MAX_CPUS) return 0;
    return __atomic_load_n(timer ? &b2l_timer_irqs[cpu] : &b2l_signal_irqs[cpu], __ATOMIC_ACQUIRE);
}

bool
b2l_cpu_ipi_ready(unsigned cpu)
{
    if (cpu >= MAX_CPUS || !b2l_cpu_irq_count(cpu, FALSE)) return false;
    return b2l_cpu_signal_ready(cpu);
}

uint64_t
b2l_irq_count(boolean_t timer)
{
    uint64_t total = 0;
    for (unsigned i = 0; i < MAX_CPUS; ++i) total += b2l_cpu_irq_count(i, timer);
    return total;
}

void
pe_init_fiq(void)
{
    unsigned cpu = cpu_number();
    if (cpu >= MAX_CPUS) panic("B2L GIC: unsupported CPU topology");
    if (b2l_gicd == 0 && cpu != 0)
        panic("B2L GIC: CPU0 did not publish controller mappings");
    if (b2l_gicd == 0) {
        DTEntry entry;
		const void *prop;
		unsigned size;
		if (SecureDTLookupEntry(NULL, "/arm-io/gic", &entry) != kSuccess ||
		    SecureDTGetProperty(entry, "reg", &prop, &size) != kSuccess ||
		    size != 4 * sizeof(uint64_t)) {
			panic("B2L GIC: missing GICv2 MMIO ranges");
		}
		const uint64_t *reg = prop;
		uint64_t soc = pe_arm_get_soc_base_phys();
		/* Refuse an unrelated firmware tree before touching controller MMIO. */
		if (soc + reg[0] != B2L_GICD_PA || soc + reg[2] != B2L_GICC_PA ||
		    reg[1] != 0x1000 || reg[3] != 0x1000) {
			panic("B2L GIC: unexpected Exynos 9820 register ranges");
		}
		b2l_gicd = ml_io_map(soc + reg[0], reg[1]);
		b2l_gicc = ml_io_map(soc + reg[2], reg[3]);
		if (!b2l_gicd || !b2l_gicc) {
			panic("B2L GIC: cannot map controller");
		}
		/* No peripheral drivers exist in the first-boot target.  Mask stale
		 * non-secure firmware SPIs; secure interrupt bits are RAZ/WI here. */
		unsigned banks = (b2l_gic_read(b2l_gicd, 0x004) & 31U) + 1;
		for (unsigned bank = 1; bank < banks; ++bank) {
			b2l_gic_write(b2l_gicd, 0x180 + bank * 4, UINT32_MAX);
			b2l_gic_write(b2l_gicd, 0x280 + bank * 4, UINT32_MAX);
		}
	}
    /* ITARGETSR0 is banked on GICv2 and reports this physical CPU's target
     * bit. Firmware/SoC topology need not number these like MPIDR Aff0. */
    /* Like Linux gic_get_cpumask, scan all banked SGI/PPI targets:
     * an implementation may expose zero in the first ITARGETSR byte. */
    unsigned target = 0, other = 0;
    for (unsigned offset = 0; !target && offset < 32; offset += 4)
        target = b2l_gic_target_word(b2l_gic_read(b2l_gicd, 0x800 + offset));
    for (unsigned i = 0; i < MAX_CPUS; ++i)
        if (i != cpu) other |= __atomic_load_n(&b2l_gic_targets[i], __ATOMIC_ACQUIRE);
    if (!b2l_gic_valid_target(target, other))
        panic("B2L GIC: cpu=%u invalid target=0x%x other=0x%x", cpu, target, other);
    __atomic_store_n(&b2l_gic_targets[cpu], target, __ATOMIC_RELEASE);
    const uint32_t sources = (1U << B2L_TIMER_INTID) | (1U << 1);
	b2l_gic_write(b2l_gicd, 0x180, UINT32_MAX); /* banked PPI/SGI masks */
	b2l_gic_write(b2l_gicd, 0x080,
	    b2l_gic_read(b2l_gicd, 0x080) | sources); /* Group 1 */
	b2l_gic_write(b2l_gicd, 0x280, sources);
	/* Banked priorities: SGI1 and virtual timer PPI27. */
	*(volatile uint8_t *)(b2l_gicd + 0x401) = 0x80;
	*(volatile uint8_t *)(b2l_gicd + 0x400 + B2L_TIMER_INTID) = 0xa0;
	b2l_gic_write(b2l_gicd, 0x100, sources);
	b2l_gic_write(b2l_gicc, 0x004, 0xff); /* priority mask */
	b2l_gic_write(b2l_gicc, 0x008, 0);    /* no priority grouping */
	/* Non-secure bit0 is EnableGrp1; bit9 selects split EOI/deactivate.
	 * Use combined EOI so GICC_EOIR deactivates as well as drops priority. */
	b2l_gic_write(b2l_gicc, 0x000,
	    (b2l_gic_read(b2l_gicc, 0x000) & ~(1U << 9)) | 1U);
	b2l_gic_write(b2l_gicd, 0x000,
	    b2l_gic_read(b2l_gicd, 0x000) | 1U);
	__builtin_arm_dsb(DSB_SY);
	__builtin_arm_isb(ISB_SY);
	kprintf("B2L GIC: GICv2 IRQ ready, timer=%u, SGI=1, CNTFRQ=%llu Hz\n",
	    B2L_TIMER_INTID, __builtin_arm_rsr64("CNTFRQ_EL0"));
}
#elif HAS_GIC_V3
#define GICR_WAKE_TIMEOUT_NS (1000000000ULL) // timeout for redistributor wakeup (default 1s)
MACHINE_TIMEOUT(gicr_wake_timeout_ns, "gicr-wake-timeout", GICR_WAKE_TIMEOUT_NS, MACHINE_TIMEOUT_UNIT_NSEC, NULL);

static vm_offset_t gicd_base;
static vm_offset_t gicr_base;
static vm_offset_t gicr_size;

static uint32_t
_gic_read32(vm_offset_t addr)
{
	return *((volatile uint32_t *) addr);
}

static uint64_t
_gic_read64(vm_offset_t addr)
{
	return *((volatile uint64_t *) addr);
}

static void
_gic_write32(vm_offset_t addr, uint32_t value)
{
	*((volatile uint32_t *) addr) = value;
}

#define gicd_read32(offset) (_gic_read32(gicd_base + (offset)))
#define gicd_write32(offset, data) (_gic_write32(gicd_base + (offset), (data)))
#define gicr_read32(offset) (_gic_read32(gicr_pe_base + (offset)))
#define gicr_write32(offset, data) (_gic_write32(gicr_pe_base + (offset), (data)))
#define gicr_read64(offset) (_gic_read64(gicr_pe_base + (offset)))

static vm_offset_t
find_gicr_pe_base()
{
	// We only care about aff1 and aff0
	uint32_t phys_id = __builtin_arm_rsr64("MPIDR_EL1") & (MPIDR_AFF1_MASK | MPIDR_AFF0_MASK);

	for (vm_offset_t offset = 0; offset < gicr_size; offset += GICR_PE_SIZE) {
		vm_offset_t gicr_pe_base = gicr_base + offset;
		uint64_t gicr_typer = gicr_read64(GICR_TYPER);
		uint32_t aff_value = (uint32_t) (gicr_typer >> GICR_TYPER_AFFINITY_VALUE_SHIFT) & (MPIDR_AFF1_MASK | MPIDR_AFF0_MASK);

		if (phys_id == aff_value) {
			return gicr_pe_base;
		}

		if (gicr_typer & GICR_TYPER_LAST) {
			break;
		}
	}

	panic("%s: cannot find GICR base for core %u", __func__, ml_get_cpu_number(phys_id));
}

void
pe_init_fiq()
{
	int error;
	DTEntry entry;

	// gicd_base is 0x0 only before it's initialized by the boot processor.
	// Avoid calling SecureDT* routines on secondary processors to avoid
	// race conditions because they are not thread-safe.
	if (!gicd_base) {
		// Find GIC DT node
		error = SecureDTLookupEntry(NULL, "/arm-io/gic", &entry);
		if (error != kSuccess) {
			panic("%s: cannot find GIC node in DT", __func__);
		}

		// Find "reg" property
		void const *prop;
		unsigned int prop_size;
		error = SecureDTGetProperty(entry, "reg", &prop, &prop_size);
		if (error != kSuccess) {
			panic("%s: cannot find GIC MMIO regions in DT", __func__);
		}

		// Need at least GICD base, GICD size, GICR base and GICR size
		if (prop_size < 4 * sizeof(uint64_t)) {
			panic("%s: incorrect reg property size in GIC DT node; expecting 32 bytes but got %u bytes", __func__, prop_size);
		}

		vm_offset_t soc_base_phys = pe_arm_get_soc_base_phys();

		uint64_t const gicd_base_prop = ((uint64_t const *) prop)[0];
		uint64_t const gicd_size_prop = ((uint64_t const *) prop)[1];
		uint64_t const gicr_base_prop = ((uint64_t const *) prop)[2];
		uint64_t const gicr_size_prop = ((uint64_t const *) prop)[3];

		// Find GICD base address
		gicd_base = ml_io_map(soc_base_phys + gicd_base_prop, gicd_size_prop);

		if (!gicd_base) {
			panic("%s: cannot map GICD region", __func__);
		}

		// Find GICR base address
		gicr_base = ml_io_map(soc_base_phys + gicr_base_prop, gicr_size_prop);

		if (!gicr_base) {
			panic("%s: cannot map GICR region", __func__);
		}

		gicr_size = gicr_size_prop;
	}

	// Find the redistributor for this processor
	vm_offset_t gicr_pe_base = find_gicr_pe_base();

	// Mark this PE to be awake
	uint32_t gicr_waker = gicr_read32(GICR_WAKER);
	if (gicr_waker & GICR_WAKER_CHILDRENASLEEP) {
		gicr_waker &= ~GICR_WAKER_PROCESSORSLEEP;

		gicr_write32(GICR_WAKER, gicr_waker);

		uint64_t gicr_wake_deadline;
		nanoseconds_to_deadline(os_atomic_load(&gicr_wake_timeout_ns, relaxed), &gicr_wake_deadline);
		while (gicr_read32(GICR_WAKER) & GICR_WAKER_CHILDRENASLEEP) {
			// Spin
			if (gicr_wake_timeout_ns > 0 && mach_absolute_time() > gicr_wake_deadline) {
				panic("%s: core %u timed out waiting for redistributor to wake up",
				    __func__, ml_get_cpu_number_local());
			}
		}
	}

	// Configure timers and legacy FIQ to be group 0
	gicr_write32(GICR_IGROUPR0, 0x81FFFFFF);

	// Enable PPI 27
	gicr_write32(GICR_ISENABLER0, (1 << 27));

	// Enable system register access
	uint64_t icc_sre = __builtin_arm_rsr64("ICC_SRE_EL1");
	icc_sre |= ICC_SRE_SRE;
	__builtin_arm_wsr64("ICC_SRE_EL1", icc_sre);
	__builtin_arm_isb(ISB_SY);

	// Set priority masks and binary point for group 0
	__builtin_arm_wsr64("ICC_BPR0_EL1", 0);
	__builtin_arm_wsr64("ICC_PMR_EL1", 0xFF);

	// Set EOI mode of this processor
	uint64_t icc_ctlr = __builtin_arm_rsr64("ICC_CTLR_EL1");
	icc_ctlr &= ~ICC_CTLR_EOIMODE;
	__builtin_arm_wsr64("ICC_CTLR_EL1", icc_ctlr);

	// Enable the forwarding of the vtimer interrupt
	uint32_t gicd_ctlr = gicd_read32(GICD_CTLR);
	gicd_ctlr |= GICD_CTLR_ENABLEGRP0;
	gicd_write32(GICD_CTLR, gicd_ctlr);
	__builtin_arm_wsr64("ICC_IGRPEN0_EL1", 1);
	__builtin_arm_isb(ISB_SY);
}
#else
void
pe_init_fiq()
{
}
#endif
